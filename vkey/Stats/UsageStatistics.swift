//
//  UsageStatistics.swift
//  vkey
//
//  Thread-safe local-only usage tracking facade coordinating StatsStore,
//  PhraseTracker, PersonalDictMiner, and SmartSwitchLearner.
//

import Carbon  // IsSecureEventInputEnabled (HIToolbox)
import Defaults
import Foundation
import os.log

private let log = OSLog(subsystem: "dev.longht.vkey", category: "UsageStatistics")

/// Tracker singleton. Stateful but thread-safe via a serial queue.
final class UsageStatistics {

  typealias StatCategory = UsageStatCategory
  typealias PromotionResult = PersonalDictMiner.PromotionResult

  /// Khi chạy test: ghi vào thư mục tạm, không đụng thống kê thật của máy.
  static let shared = UsageStatistics(
    storageDir: RuntimeEnvironment.isRunningTests
      ? RuntimeEnvironment.testScratchDirectory("stats") : nil)

  private var counters = WeekBucket()
  private var phraseTracker = PhraseTracker()
  /// Từ / cụm có nghĩa qua nhiều tuần (xem `MeaningfulUsageModel`).
  private var meaningful = MeaningfulUsageModel()
  /// Tối đa 2 âm tiết có nghĩa vừa ghi (cho cụm 2–3 âm tiết).
  private var meaningfulRecent: [String] = []
  private static let meaningfulModelName = "meaningful-usage"
  private let store: StatsStore
  private let queue = DispatchQueue(label: "dev.longht.vkey.stats", qos: .utility)
  private let isSecureInput: () -> Bool
  private var pendingFlushItem: DispatchWorkItem?
  private let promotionThreshold = 5

  var storageDir: URL { store.storageDir }

  init(
    storageDir: URL? = nil,
    isSecureInput: @escaping () -> Bool = UsageStatistics.isSecureInputActive
  ) {
    self.store = StatsStore(storageDir: storageDir, maxWeeksRetained: 4)
    self.isSecureInput = isSecureInput
    let loadedModel = store.loadModel(MeaningfulUsageModel.self, name: Self.meaningfulModelName)
    queue.sync {
      if let loadedModel { meaningful = loadedModel }
      if let loaded = store.loadCurrentWeek() {
        counters = loaded
      }
      rotateIfNeeded()
      meaningful.decay(toWeek: counters.weekId)
    }
  }

  // MARK: - Static Utilities

  static func isSecureInputActive() -> Bool {
    IsSecureEventInputEnabled()
  }

  /// Lọc từ "sạch" để hiển thị trong bảng Top words.
  static func isCleanTopWord(_ word: String, category: StatCategory) -> Bool {
    let normalized = word.normalizedDictionaryToken
    guard normalized.count >= 2 else { return false }
    if LexiconManager.shared.personalDictionary().deny.contains(normalized) { return false }
    switch category {
    case .meaningfulPhrase:
      return true
    case .vietnamese, .vietnamesePhrase:
      return LexiconManager.shared.isVietnameseWord(normalized)
        || LexiconManager.shared.shouldKeepVietnamese(normalized)
    case .english, .englishPhrase:
      return !LexiconManager.shared.isVietnameseWord(normalized)
    case .app:
      return true
    }
  }

  // MARK: - Hot Path

  func recordCommit(
    decision: SpellDecision,
    rawInput: String,
    transformed: String,
    appBundleId: String?,
    typoCorrectionApplied: Bool = false,
    needsRecovery: Bool = false,
    correctedTo: String? = nil
  ) {
    guard Defaults[.statisticsEnabled] else { return }
    guard !isSecureInput() else { return }
    queue.async { [weak self] in
      self?.applyCommit(
        decision: decision,
        rawInput: rawInput,
        transformed: transformed,
        appBundleId: appBundleId,
        typoCorrectionApplied: typoCorrectionApplied,
        needsRecovery: needsRecovery,
        correctedTo: correctedTo
      )
    }
  }

  // MARK: - Nhật ký tự sửa

  struct TypoLogEntry: Equatable, Identifiable {
    let raw: String
    let corrected: String
    let count: Int
    var id: String { "\(raw)\t\(corrected)" }
  }

  static func typoLogKey(raw: String, corrected: String) -> String {
    "\(raw.lowercased())\t\(corrected.lowercased())"
  }

  /// ⌫ hoàn tác ngay sau một lần tự sửa: bớt một lần trong nhật ký và bộ đếm tuần.
  func recordTypoUndo(raw: String, corrected: String) {
    guard Defaults[.statisticsEnabled] else { return }
    queue.async { [weak self] in
      guard let self else { return }
      self.rotateIfNeeded()
      let key = Self.typoLogKey(raw: raw, corrected: corrected)
      if let n = self.counters.typoCorrectionLog[key] {
        self.counters.typoCorrectionLog[key] = n > 1 ? n - 1 : nil
      }
      self.counters.typoCorrectionsApplied = max(0, self.counters.typoCorrectionsApplied - 1)
      self.scheduleFlush()
    }
  }

  /// Nhật ký tự sửa tuần này, nhiều lần nhất trước.
  func typoCorrectionLogThisWeek() -> [TypoLogEntry] {
    queue.sync {
      rotateIfNeeded()
      return counters.typoCorrectionLog.compactMap { key, count in
        let parts = key.split(separator: "\t", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        return TypoLogEntry(raw: parts[0], corrected: parts[1], count: count)
      }
      .sorted { $0.count != $1.count ? $0.count > $1.count : $0.raw < $1.raw }
    }
  }

  func removeTypoLogEntry(raw: String, corrected: String) {
    queue.async { [weak self] in
      guard let self else { return }
      self.counters.typoCorrectionLog.removeValue(forKey: Self.typoLogKey(raw: raw, corrected: corrected))
      self.scheduleFlush()
    }
  }

  func recordSmartSwitchFire(toApp: String?) {
    guard Defaults[.statisticsEnabled] else { return }
    queue.async { [weak self] in
      guard let self else { return }
      self.rotateIfNeeded()
      self.counters.smartSwitchFires += 1
      if let app = toApp {
        self.counters.appCounts[app, default: 0] += 1
      }
      self.phraseTracker.resetAll()
      self.meaningfulRecent.removeAll()
      self.scheduleFlush()
    }
  }

  // MARK: - Public Reads & Backup

  func currentWeekSummary() -> UsageSummary {
    queue.sync {
      rotateIfNeeded()
      return counters.summary(promotedAllow: [], promotedKeep: [])
    }
  }

  func historicalSummaries() -> [UsageSummary] {
    queue.sync { store.historicalSummaries() }
  }

  // MARK: - Tín hiệu cá nhân cho tự sửa (chỉ đọc)

  private let personalUsageLock = NSLock()
  private var personalUsageSnapshot = PersonalUsage.empty
  private var personalUsageBuiltAt = Date.distantPast
  /// Dựng lại ảnh chụp tối đa mỗi chừng này giây (đọc lịch sử từ đĩa).
  private let personalUsageRefreshInterval: TimeInterval = 120

  /// Tần suất các từ / cụm có nghĩa người dùng hay gõ (`MeaningfulUsageModel`, nhiều tuần),
  /// cho `TypoCorrector` xếp hạng. Chỉ gồm âm tiết / cụm mà MỌI âm tiết có trong từ điển tự
  /// sửa; không đọc từ điển cá nhân. Trả ngay ảnh chụp đang có (có thể rỗng), dựng lại ở
  /// nền khi đã cũ — an toàn gọi trên luồng event tap. Tắt thống kê → rỗng.
  func personalUsage(now: Date = Date()) -> PersonalUsage {
    guard Defaults[.statisticsEnabled] else { return .empty }
    personalUsageLock.lock()
    let snapshot = personalUsageSnapshot
    let stale = now.timeIntervalSince(personalUsageBuiltAt) >= personalUsageRefreshInterval
    if stale { personalUsageBuiltAt = now }
    personalUsageLock.unlock()
    if stale {
      queue.async { [weak self] in self?.rebuildPersonalUsage() }
    }
    return snapshot
  }

  /// Dựng ảnh chụp ngay (đồng bộ). Dùng lúc khởi động ở nền và trong test.
  func rebuildPersonalUsageNow() {
    queue.sync { rebuildPersonalUsage() }
  }

  /// Chạy trên `queue`. Đọc mô hình từ / cụm có nghĩa (nhiều tuần, đã suy giảm).
  private func rebuildPersonalUsage() {
    let usage = meaningful.personalUsage()
    personalUsageLock.lock()
    personalUsageSnapshot = usage
    personalUsageLock.unlock()
  }

  func diagnosticReport() -> String {
    queue.sync { store.diagnosticReport(current: counters) }
  }

  func allWeekBucketsForExport() -> [WeekBucketExport] {
    queue.sync {
      rotateIfNeeded()
      return store.allWeekBucketsForExport(current: counters)
    }
  }

  @discardableResult
  func restoreFromBackup(_ buckets: [WeekBucketExport]) -> Int {
    queue.sync {
      var restored = 0
      let currentId = WeekId.current()
      for bucket in buckets {
        guard WeekId.isValid(bucket.weekId) else {
          os_log("UsageStatistics.restoreFromBackup: bỏ qua weekId không hợp lệ %{public}@",
                 log: log, type: .error, bucket.weekId)
          continue
        }
        if bucket.weekId == currentId {
          counters = bucket
          flushNow()
          restored += 1
        } else if store.writeClosedWeekBucket(bucket) {
          restored += 1
        }
      }
      return restored
    }
  }

  func aggregatedTopVietnameseWords(threshold: Int = 10) -> [WordCount] {
    var totals: [String: Int] = [:]
    for week in [currentWeekSummary()] + historicalSummaries() {
      for wc in week.topVietnameseWords {
        totals[wc.word, default: 0] += wc.count
      }
    }
    return totals
      .filter { $0.value >= threshold }
      .map { WordCount(word: $0.key, count: $0.value) }
      .sorted { $0.count > $1.count }
  }

  func aggregatedTopVietnamesePhrases(
    minWords: Int = 2, maxWords: Int = 4, threshold: Int = 10
  ) -> [WordCount] {
    queue.sync {
      PhraseTracker.aggregatedVietnamesePhrases(
        from: counters, minWords: minWords, maxWords: maxWords, threshold: threshold
      )
    }
  }

  func aggregatedTopEnglishPhrases(
    minWords: Int = 2, maxWords: Int = 3, threshold: Int = 3
  ) -> [WordCount] {
    queue.sync {
      PhraseTracker.aggregatedEnglishPhrases(
        from: counters, minWords: minWords, maxWords: maxWords, threshold: threshold
      )
    }
  }

  func computeSmartSwitchAutoLearn() -> [String: AppSmartSwitchState] {
    queue.sync { SmartSwitchLearner.computeAutoLearn(from: counters) }
  }

  @discardableResult
  func performWeeklyFeedback() -> UsageSummary {
    queue.sync {
      rotateIfNeeded()
      let suggestions = PersonalDictMiner.computePendingSuggestions(
        enRestoreStreak: counters.enRestoreStreak,
        vnKeepStreak: counters.vnKeepStreak,
        personal: LexiconManager.shared.personalDictionary(),
        threshold: promotionThreshold
      )
      appendToPendingSuggestions(suggestions)
      let summary = counters.summary(promotedAllow: [], promotedKeep: [])
      flushNow()
      return summary
    }
  }

  // MARK: - Deletion & Lifecycle

  func removeTopEntry(word: String, category: StatCategory) {
    removeFromCurrentWeek(word: word, category: category)
    guard category == .english else { return }
    let norm = word.normalizedDictionaryToken
    var deny = Defaults[.userDenyWords]
    guard !deny.contains(where: { $0.normalizedDictionaryToken == norm }) else { return }
    deny.append(norm)
    Defaults[.userDenyWords] = deny
  }

  func removeFromCurrentWeek(word: String, category: StatCategory) {
    queue.async { [weak self] in
      guard let self else { return }
      self.rotateIfNeeded()
      switch category {
      case .vietnamese:
        self.counters.vnWordCounts.removeValue(forKey: word)
        self.counters.vnKeepStreak.removeValue(forKey: word)
      case .english:
        self.counters.enWordCounts.removeValue(forKey: word)
        self.counters.enRestoreStreak.removeValue(forKey: word)
      case .app:
        self.counters.appCounts.removeValue(forKey: word)
      case .vietnamesePhrase:
        PhraseTracker.removePhrase(word, kind: .vietnamese, from: &self.counters)
      case .englishPhrase:
        PhraseTracker.removePhrase(word, kind: .english, from: &self.counters)
      case .meaningfulPhrase:
        self.meaningful.remove(word)
        self.rebuildPersonalUsage()
      }
      self.scheduleFlush()
    }
  }

  func flushSynchronously() {
    queue.sync { [weak self] in self?.flushNow() }
  }

  func clearAll() {
    queue.sync {
      pendingFlushItem?.cancel()
      pendingFlushItem = nil
      store.clearAllFiles()
      counters = WeekBucket(weekId: counters.weekId, weekEnd: counters.weekEnd)
      phraseTracker.resetAll()
      meaningful = MeaningfulUsageModel(decayedWeekId: counters.weekId)
      meaningfulRecent.removeAll()
    }
    personalUsageLock.lock()
    personalUsageSnapshot = .empty
    personalUsageLock.unlock()
  }

  // MARK: - Từ / cụm có nghĩa

  /// Cụm có nghĩa hay dùng (điểm ≥ `minScore`), giảm dần.
  func meaningfulTopPhrases(minScore: Double = 2, limit: Int = 50) -> [WordCount] {
    queue.sync {
      meaningful.topPhrases(minScore: minScore, limit: limit)
        .map { WordCount(word: $0.phrase, count: Int($0.score.rounded())) }
    }
  }

  func removeMeaningfulEntry(_ entry: String) {
    queue.async { [weak self] in
      guard let self else { return }
      self.meaningful.remove(entry)
      self.rebuildPersonalUsage()
      self.scheduleFlush()
    }
  }

  func meaningfulUsageForExport() -> MeaningfulUsageModel {
    queue.sync { meaningful }
  }

  /// Gộp mô hình từ bản sao lưu (lấy điểm lớn hơn từng mục).
  func restoreMeaningfulUsage(_ model: MeaningfulUsageModel) {
    queue.sync {
      meaningful.merge(model)
      rebuildPersonalUsage()
      flushNow()
    }
  }

  // MARK: - Internal Bookkeeping

  private func rotateIfNeeded() {
    let current = WeekId.current()
    guard counters.weekId != current else { return }
    store.closeWeek(counters, nextWeekId: current)
    counters = WeekBucket()
    meaningful.decay(toWeek: current)
  }

  private func applyCommit(
    decision: SpellDecision,
    rawInput: String,
    transformed: String,
    appBundleId: String?,
    typoCorrectionApplied: Bool,
    needsRecovery: Bool,
    correctedTo: String? = nil
  ) {
    rotateIfNeeded()
    counters.wordsTotal += 1

    let rawToken = rawInput.normalizedDictionaryToken
    let vnToken = transformed.normalizedDictionaryToken
    let trackPerToken = !needsRecovery

    if case .keepVietnamese = decision, trackPerToken {
      let dictionary = AutocorrectDictionary.shared
      if !dictionary.isLoaded { dictionary.warmUp() }  // đang trên `queue`, không phải event tap
      meaningful.record(vnToken, recent: &meaningfulRecent, isMeaningful: dictionary.containsSyllable)
    } else {
      meaningfulRecent.removeAll()
    }

    switch decision {
    case .keepVietnamese:
      counters.wordsKeptVietnamese += 1
      if trackPerToken, !vnToken.isEmpty {
        counters.vnWordCounts[vnToken, default: 0] += 1
        counters.vnKeepStreak[vnToken, default: 0] += 1
        phraseTracker.recordVietnamese(token: vnToken, into: &counters)
      } else {
        phraseTracker.resetVietnamese()
      }
      phraseTracker.resetEnglish()
    case .restoreRawEnglish:
      counters.wordsRestoredEnglish += 1
      if trackPerToken, !rawToken.isEmpty {
        counters.enWordCounts[rawToken, default: 0] += 1
        counters.enRestoreStreak[rawToken, default: 0] += 1
        phraseTracker.recordEnglish(token: rawToken, into: &counters)
      } else {
        phraseTracker.resetEnglish()
      }
      phraseTracker.resetVietnamese()
    case .keepRaw:
      counters.wordsKeptRaw += 1
      if trackPerToken, !rawToken.isEmpty {
        counters.enWordCounts[rawToken, default: 0] += 1
        phraseTracker.recordEnglish(token: rawToken, into: &counters)
      } else {
        phraseTracker.resetEnglish()
      }
      phraseTracker.resetVietnamese()
    case .suggest:
      counters.wordsSuggested += 1
    case .unknownVietnamese:
      // Từ lạ (chữ có dấu không phải âm tiết thật): đếm cùng nhóm "có gợi ý", KHÔNG
      // ghi theo từ (không để chuỗi lạ vào streak giữ/trả → không tự học thành từ cá nhân).
      counters.wordsSuggested += 1
      phraseTracker.resetVietnamese()
      phraseTracker.resetEnglish()
    case .correctTypo:
      // Đã tự sửa gõ thừa / lặp phím: đếm "có gợi ý", KHÔNG ghi theo từ — chữ tự sửa
      // không được tự nuôi tín hiệu cá nhân của chính bộ sửa.
      counters.wordsSuggested += 1
      phraseTracker.resetVietnamese()
      phraseTracker.resetEnglish()
    }

    if typoCorrectionApplied {
      counters.typoCorrectionsApplied += 1
      if let correctedTo, !rawInput.isEmpty {
        counters.typoCorrectionLog[Self.typoLogKey(raw: rawInput, corrected: correctedTo), default: 0] += 1
      }
    }
    if let app = appBundleId, !app.isEmpty {
      counters.appCounts[app, default: 0] += 1
      switch decision {
      case .keepVietnamese:
        counters.appLanguageVnCounts[app, default: 0] += 1
      case .restoreRawEnglish, .keepRaw:
        counters.appLanguageEnCounts[app, default: 0] += 1
      case .unknownVietnamese, .correctTypo:
        // Người dùng đang gõ tiếng Việt (chữ đã lên dấu), dù chữ bị trả thô hay sửa.
        counters.appLanguageVnCounts[app, default: 0] += 1
      case .suggest:
        break
      }
      let today = Calendar(identifier: .iso8601).component(.weekday, from: Date())
      var days = counters.appLanguageDays[app] ?? []
      if !days.contains(today) { days.append(today) }
      counters.appLanguageDays[app] = days
    }

    trimDict(&counters.vnWordCounts, max: 500)
    trimDict(&counters.enWordCounts, max: 500)
    trimDict(&counters.vnPhraseCounts2, max: 300)
    trimDict(&counters.vnPhraseCounts3, max: 300)
    trimDict(&counters.vnPhraseCounts4, max: 200)
    trimDict(&counters.enPhraseCounts2, max: 300)
    trimDict(&counters.enPhraseCounts3, max: 300)
    trimDict(&counters.typoCorrectionLog, max: 300)

    scheduleFlush()
  }

  private func trimDict(_ dict: inout [String: Int], max: Int) {
    guard dict.count > max + max / 4 else { return }
    let keepers = dict.sorted { $0.value > $1.value }.prefix(max)
    dict = Dictionary(uniqueKeysWithValues: keepers.map { ($0.key, $0.value) })
  }

  private func scheduleFlush() {
    pendingFlushItem?.cancel()
    let item = DispatchWorkItem { [weak self] in self?.flushNow() }
    pendingFlushItem = item
    queue.asyncAfter(deadline: .now() + 10, execute: item)
  }

  private func flushNow() {
    store.saveCurrentWeek(counters)
    store.saveModel(meaningful, name: Self.meaningfulModelName)
  }

  private func appendToPendingSuggestions(_ new: [PendingDictSuggestion]) {
    DispatchQueue.main.async {
      var pending = Defaults[.pendingDictSuggestions]
      let existingIds = Set(pending.map { $0.id })
      for s in new where !existingIds.contains(s.id) {
        pending.append(s)
      }
      Defaults[.pendingDictSuggestions] = pending
    }
  }
}
