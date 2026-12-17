//
//  UsageStatistics.swift
//  vkey
//
//  Thread-safe local-only usage tracking facade coordinating StatsStore,
//  PhraseTracker, PersonalDictMiner, and SmartSwitchLearner.
//  (~380 dòng: stored properties + đường ghi nóng + vòng đời không tách được sang extension;
//  phần TypoLog / Backup / Meaningful / SmartSwitch ở các tệp `UsageStatistics+*.swift`.)
//

import Carbon  // IsSecureEventInputEnabled (HIToolbox)
import Defaults
import Foundation
import os
import os.log
import VKeyCore

/// Tracker singleton. Stateful but thread-safe via a serial queue.
final class UsageStatistics {

  typealias StatCategory = UsageStatCategory
  typealias PromotionResult = PersonalDictMiner.PromotionResult

  /// Khi chạy test: ghi vào thư mục tạm và không phụ thuộc trạng thái khoá màn hình / Secure Input
  /// của máy thật (bản chạy thật luôn kiểm `IsSecureEventInputEnabled()`).
  static let shared = UsageStatistics(
    storageDir: RuntimeEnvironment.isRunningTests
      ? RuntimeEnvironment.testScratchDirectory("stats") : nil,
    isSecureInput: RuntimeEnvironment.isRunningTests
      ? { false } : UsageStatistics.isSecureInputActive)

  var counters = WeekBucket()
  var phraseTracker = PhraseTracker()
  /// Từ / cụm có nghĩa qua nhiều tuần (xem `MeaningfulUsageModel`).
  var meaningful = MeaningfulUsageModel()
  /// Mệnh đề âm tiết có nghĩa đang mở — sẽ được phân đoạn DP (`PhraseSegmenter.segments`)
  /// khi kết mệnh đề / dấu câu / đổi app / quá 12 âm tiết / lưu xuống đĩa.
  var meaningfulClause: [String] = []
  static let meaningfulModelName = "meaningful-usage"
  /// Sổ lỗi gõ qua nhiều tuần (xem `TypoBookModel`).
  var typoBook = TypoBookModel()
  static let typoBookModelName = "typo-book"
  /// Ảnh chụp cặp được tin của `typoBook`, đọc trên luồng event tap.
  let trustedTyposState = OSAllocatedUnfairLock(initialState: TrustedTypoPairs.empty)
  let store: StatsStore
  let queue = DispatchQueue(label: "dev.longht.vkey.stats", qos: .utility)
  let isSecureInput: () -> Bool
  private var pendingFlushItem: DispatchWorkItem?
  private let promotionThreshold = 5
  /// Cờ nhanh tránh đẩy tác vụ rỗng lên `queue` khi `breakPhraseContext()` gọi lặp.
  private let phraseContextLock = OSAllocatedUnfairLock(initialState: false)

  var storageDir: URL { store.storageDir }

  init(
    storageDir: URL? = nil,
    isSecureInput: @escaping () -> Bool = UsageStatistics.isSecureInputActive
  ) {
    self.store = StatsStore(storageDir: storageDir, maxWeeksRetained: 4)
    self.isSecureInput = isSecureInput
    let loadedModel = store.loadModel(MeaningfulUsageModel.self, name: Self.meaningfulModelName)
    let loadedBook = store.loadModel(TypoBookModel.self, name: Self.typoBookModelName)
    queue.sync {
      if let loadedModel { meaningful = loadedModel }
      if let loaded = store.loadCurrentWeek() {
        counters = loaded
      }
      if let loadedBook {
        typoBook = loadedBook
      } else {
        // Lần đầu có sổ: nạp nhật ký tự sửa tuần này (tuần đã đóng chỉ còn tổng số).
        typoBook.seed(fromWeeklyLog: counters.typoCorrectionLog)
      }
      rotateIfNeeded()
      meaningful.decay(toWeek: counters.weekId)
      typoBook.decay(toWeek: counters.weekId)
      refreshTrustedTypos()
    }
  }

  // MARK: - Static Utilities

  static func isSecureInputActive() -> Bool {
    IsSecureEventInputEnabled()
  }

  /// Lọc từ "sạch" có nghĩa trong từ điển để hiển thị trong bảng Top words.
  static func isCleanTopWord(_ word: String, category: StatCategory) -> Bool {
    let normalized = word.nfcDictionaryToken
    guard !normalized.isEmpty else { return false }
    let lexicon = LexiconManager.shared
    let personal = lexicon.personalDictionary()
    if LexiconManager.isPersonalDictionaryEnabled, personal.isDenied(normalized) { return false }
    switch category {
    case .meaningfulPhrase:
      return true
    case .vietnamese, .vietnamesePhrase:
      guard normalized.count >= 2 || (normalized.count == 1 && VietnameseText.hasDiacritic(normalized)) else {
        return false
      }
      return lexicon.isMeaningfulVietnameseSyllable(normalized)
        || lexicon.shouldKeepVietnamese(normalized)
        || (LexiconManager.isPersonalDictionaryEnabled
            && personal.allowsVietnameseWithDiacritic(normalized))
    case .english, .englishPhrase:
      guard normalized.count >= 2 else { return false }
      if lexicon.hasFullEnglishDictionary {
        return lexicon.isMeaningfulEnglishWord(normalized)
      }
      return normalized.isASCIIAlphabeticWord && !lexicon.isBaseVietnameseWord(normalized)
    case .app:
      return true
    }
  }

  /// Từ tiếng Anh có nghĩa đủ điều kiện vào thống kê từ / cụm tiếng Anh.
  private static func isStatEnglishWord(_ token: String) -> Bool {
    guard token.count >= 2, token.isASCIIAlphabeticWord else { return false }
    let lexicon = LexiconManager.shared
    if lexicon.hasFullEnglishDictionary {
      return lexicon.isMeaningfulEnglishWord(token)
    }
    return !lexicon.isBaseVietnameseWord(token)
  }

  /// Từ tiếng Việt có nghĩa đủ điều kiện vào thống kê từ tiếng Việt tuần.
  /// Tham số `prevalidatedMeaningful` tránh gọi lại `isMeaningfulVietnameseSyllable` khi
  /// `applyCommit` đã kiểm tra cho `MeaningfulUsageModel`.
  private static func isStatVietnameseWord(
    _ token: String,
    prevalidatedMeaningful: Bool? = nil
  ) -> Bool {
    guard !token.isEmpty, !token.contains(" ") else { return false }
    let lexicon = LexiconManager.shared
    let usePersonal = LexiconManager.isPersonalDictionaryEnabled
    let personal = usePersonal ? lexicon.personalDictionary() : nil
    if let personal, personal.isDenied(token) {
      return false
    }
    if prevalidatedMeaningful ?? lexicon.isMeaningfulVietnameseSyllable(token) {
      return true
    }
    if lexicon.shouldKeepVietnamese(token) {
      return true
    }
    if let personal, personal.allowsVietnameseWithDiacritic(token) {
      return true
    }
    return false
  }

  // MARK: - Hot Path

  func recordCommit(
    decision: SpellDecision,
    rawInput: String,
    transformed: String,
    appBundleId: String?,
    typoCorrectionApplied: Bool = false,
    needsRecovery: Bool = false,
    correctedTo: String? = nil,
    keepsPhraseContext: Bool = true
  ) {
    guard HotPathFlags.current.statisticsEnabled else { return }
    guard !isSecureInput() else { return }
    setHasActivePhraseContext(keepsPhraseContext)
    queue.async { [weak self] in
      self?.applyCommit(
        decision: decision,
        rawInput: rawInput,
        transformed: transformed,
        appBundleId: appBundleId,
        typoCorrectionApplied: typoCorrectionApplied,
        needsRecovery: needsRecovery,
        correctedTo: correctedTo,
        keepsPhraseContext: keepsPhraseContext
      )
    }
  }

  /// Ghi nhận từ kết thúc mà `CommitPolicy.evaluate` trả `nil` (`current == rawInput` — từ
  /// tiếng Việt không dấu như `anh`, `em`, `cho`, `sinh`, `ty`, `ban`, hoặc từ tiếng Anh thuần
  /// không dính phím Telex như `hello`, `swift`, `git`). Phân loại theo từ điển Việt–Anh và
  /// ngữ cảnh trái trên `queue` nền; không chạm luồng event tap.
  func recordUnmarkedCommit(
    word: String,
    appBundleId: String?,
    hasVietnameseLeftContext: Bool,
    keepsPhraseContext: Bool = true
  ) {
    guard HotPathFlags.current.statisticsEnabled else { return }
    guard !isSecureInput() else { return }
    setHasActivePhraseContext(keepsPhraseContext)
    queue.async { [weak self] in
      self?.applyUnmarkedCommit(
        word: word,
        appBundleId: appBundleId,
        hasVietnameseLeftContext: hasVietnameseLeftContext,
        keepsPhraseContext: keepsPhraseContext
      )
    }
  }

  /// Cắt chuỗi cụm đang mở (dấu câu, Enter/Tab, click chuột, đổi app, phím di chuyển, macro,
  /// ⌫ lùi qua ranh giới từ) để chữ cuối câu/app trước không ghép nhầm với chữ đầu câu/app sau.
  func breakPhraseContext() {
    guard HotPathFlags.current.statisticsEnabled else { return }
    let active: Bool = phraseContextLock.withLock { flag in
      let wasActive = flag
      flag = false
      return wasActive
    }
    guard active else { return }
    queue.async { [weak self] in
      self?.phraseTracker.resetAll()
      self?.commitPendingMeaningfulClause()
    }
  }

  private func setHasActivePhraseContext(_ active: Bool) {
    phraseContextLock.withLock { $0 = active }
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

  struct PersonalUsageState {
    var snapshot = PersonalUsage.empty
    var builtAt = Date.distantPast
    var dirty = false
  }

  let personalUsageState = OSAllocatedUnfairLock(initialState: PersonalUsageState())
  /// Dựng lại ảnh chụp từ `meaningful` trong RAM tối đa mỗi chừng này giây khi có ghi mới.
  let personalUsageRefreshInterval: TimeInterval = 15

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
    minWords: Int = 2, maxWords: Int = 4, threshold: Int = 10,
    excludePureFunction: Bool = true
  ) -> [WordCount] {
    queue.sync {
      PhraseTracker.aggregatedVietnamesePhrases(
        from: counters, minWords: minWords, maxWords: maxWords, threshold: threshold,
        excludePureFunction: excludePureFunction
      )
    }
  }

  func aggregatedTopEnglishPhrases(
    minWords: Int = 2, maxWords: Int = 3, threshold: Int = 3,
    excludePureFunction: Bool = true
  ) -> [WordCount] {
    queue.sync {
      PhraseTracker.aggregatedEnglishPhrases(
        from: counters, minWords: minWords, maxWords: maxWords, threshold: threshold,
        excludePureFunction: excludePureFunction
      )
    }
  }

  struct DashboardSnapshot {
    let summary: UsageSummary
    let historical: [UsageSummary]
    let meaningfulPhrases: [WordCount]
    let typoLog: [TypoBookEntry]
    let topVNPhrases: [WordCount]
    let topENPhrases: [WordCount]
  }

  /// Tải toàn bộ dữ liệu tab Thống kê trong một lượt bất đồng bộ trên `queue`, trả về main thread.
  func loadDashboardSnapshot(completion: @escaping (DashboardSnapshot) -> Void) {
    queue.async { [weak self] in
      guard let self else { return }
      self.rotateIfNeeded()
      let summary = self.counters.summary(promotedAllow: [], promotedKeep: [])
      let historical = self.store.historicalSummaries()
      let meaningfulPhrases = self.meaningfulSnapshotWithPendingClause()
        .topPhrases(minScore: 2, limit: 100)
        .map { WordCount(word: $0.phrase, count: Int($0.score.rounded())) }
      let typoLog = self.typoBook.topEntries(limit: 15).map { item in
        TypoBookEntry(
          raw: item.raw, word: item.word,
          applied: Int(item.entry.applied.rounded()),
          missed: Int(item.entry.missed.rounded()),
          undone: Int(item.entry.undone.rounded()),
          trusted: item.entry.isTrusted)
      }
      let topVNPhrases = PhraseTracker.aggregatedVietnamesePhrases(
        from: self.counters, minWords: 2, maxWords: 3, threshold: 3, excludePureFunction: true)
      let topENPhrases = PhraseTracker.aggregatedEnglishPhrases(
        from: self.counters, minWords: 2, maxWords: 3, threshold: 3, excludePureFunction: true)
      let snapshot = DashboardSnapshot(
        summary: summary,
        historical: historical,
        meaningfulPhrases: meaningfulPhrases,
        typoLog: typoLog,
        topVNPhrases: topVNPhrases,
        topENPhrases: topENPhrases
      )
      DispatchQueue.main.async {
        completion(snapshot)
      }
    }
  }

  @discardableResult
  func performWeeklyFeedback() -> UsageSummary {
    queue.sync {
      let (summary, suggestions) = computeWeeklyFeedbackOnQueue()
      appendToPendingSuggestions(suggestions)
      return summary
    }
  }

  /// Chạy phản hồi từ điển cá nhân bất đồng bộ trên `queue` (không chặn main thread),
  /// gộp đề xuất vào `Defaults[.pendingDictSuggestions]` trên main rồi gọi `completion`.
  func performWeeklyFeedbackAsync(
    completion: @escaping (_ summary: UsageSummary, _ pendingCount: Int) -> Void
  ) {
    queue.async { [weak self] in
      guard let self else { return }
      let (summary, suggestions) = self.computeWeeklyFeedbackOnQueue()
      self.appendToPendingSuggestions(suggestions) { totalPending in
        completion(summary, totalPending)
      }
    }
  }

  private func computeWeeklyFeedbackOnQueue() -> (summary: UsageSummary, suggestions: [PendingDictSuggestion]) {
    rotateIfNeeded()
    let suggestions = PersonalDictMiner.computePendingSuggestions(
      enRestoreStreak: counters.enRestoreStreak,
      vnKeepStreak: counters.vnKeepStreak,
      personal: LexiconManager.shared.personalDictionary(),
      threshold: promotionThreshold
    )
    let summary = counters.summary(promotedAllow: [], promotedKeep: [])
    flushNow()
    return (summary, suggestions)
  }

  // MARK: - Deletion & Lifecycle

  func removeTopEntry(
    word: String, category: StatCategory, completion: (() -> Void)? = nil
  ) {
    if category == .english {
      let norm = word.normalizedDictionaryToken
      var deny = Defaults[.userDenyWords]
      if !deny.contains(where: { $0.normalizedDictionaryToken == norm }) {
        deny.append(norm)
        Defaults[.userDenyWords] = deny
      }
    }
    removeFromCurrentWeek(word: word, category: category, completion: completion)
  }

  func removeFromCurrentWeek(
    word: String, category: StatCategory, completion: (() -> Void)? = nil
  ) {
    queue.async { [weak self] in
      guard let self else { return }
      self.rotateIfNeeded()
      let normalized = word.nfcDictionaryToken
      switch category {
      case .vietnamese:
        self.commitPendingMeaningfulClause()
        self.counters.vnWordCounts.removeValue(forKey: word)
        self.counters.vnWordCounts.removeValue(forKey: normalized)
        self.counters.vnKeepStreak.removeValue(forKey: word)
        self.counters.vnKeepStreak.removeValue(forKey: normalized)
        self.meaningful.remove(normalized)
        self.rebuildPersonalUsage()
      case .english:
        self.counters.enWordCounts.removeValue(forKey: word)
        self.counters.enWordCounts.removeValue(forKey: normalized)
        self.counters.enRestoreStreak.removeValue(forKey: word)
        self.counters.enRestoreStreak.removeValue(forKey: normalized)
      case .app:
        self.counters.appCounts.removeValue(forKey: word)
      case .vietnamesePhrase:
        PhraseTracker.removePhrase(word, kind: .vietnamese, from: &self.counters)
      case .englishPhrase:
        PhraseTracker.removePhrase(word, kind: .english, from: &self.counters)
      case .meaningfulPhrase:
        self.commitPendingMeaningfulClause()
        self.meaningful.remove(word)
        self.rebuildPersonalUsage()
      }
      self.scheduleFlush()
      if let completion {
        DispatchQueue.main.async(execute: completion)
      }
    }
  }

  func flushSynchronously() {
    queue.sync { [weak self] in self?.flushNow(commitClause: true) }
  }

  func clearAll() {
    queue.sync {
      pendingFlushItem?.cancel()
      pendingFlushItem = nil
      store.clearAllFiles()
      counters = WeekBucket()
      phraseTracker.resetAll()
      meaningful = MeaningfulUsageModel(decayedWeekId: counters.weekId)
      meaningfulClause.removeAll()
      typoBook = TypoBookModel(decayedWeekId: counters.weekId)
      refreshTrustedTypos()
    }
    personalUsageState.withLock { state in
      state.snapshot = .empty
      state.builtAt = Date()
      state.dirty = false
    }
    setHasActivePhraseContext(false)
  }

  // MARK: - Internal Bookkeeping

  func rotateIfNeeded() {
    let current = WeekId.current()
    guard counters.weekId != current else { return }
    store.closeWeek(counters, nextWeekId: current)
    counters = WeekBucket()
    meaningful.decay(toWeek: current)
    typoBook.decay(toWeek: current)
    refreshTrustedTypos()
  }

  /// Tần suất tối thiểu (Zipf × 100) để một âm tiết không dấu giao thoa Việt–Anh (vd `ban`,
  /// `con`, `cho`, `tin`) đứng đầu câu không ngữ cảnh được tính là tiếng Việt thay vì tiếng Anh.
  private static let ambiguousUnmarkedVnMinFreq = 350

  private func applyUnmarkedCommit(
    word: String,
    appBundleId: String?,
    hasVietnameseLeftContext: Bool,
    keepsPhraseContext: Bool
  ) {
    let token = word.nfcDictionaryToken
    guard !token.isEmpty, !token.contains(" ") else {
      commitPendingMeaningfulClause()
      phraseTracker.resetAll()
      return
    }
    let dictionary = AutocorrectDictionary.shared
    if !dictionary.isLoaded { dictionary.warmUp() }  // đang trên `queue`, không phải event tap

    let lexicon = LexiconManager.shared
    let isVN = lexicon.isMeaningfulVietnameseSyllable(token)
    let isEN = lexicon.isMeaningfulEnglishWord(token)

    let decision: SpellDecision?
    if isVN && !isEN {
      decision = .keepVietnamese
    } else if !isVN && isEN {
      decision = .keepRaw
    } else if isVN && isEN {
      if hasVietnameseLeftContext {
        decision = .keepVietnamese
      } else if !phraseTracker.isEnglishEmpty {
        decision = .keepRaw
      } else if dictionary.frequency(token) >= Self.ambiguousUnmarkedVnMinFreq {
        decision = .keepVietnamese
      } else {
        decision = .keepRaw
      }
    } else {
      // Từ không thuộc từ điển Việt lẫn Anh (mã, tên viết tắt, chuỗi gõ hỏng): cắt chuỗi cụm
      // để hai từ đứng hai bên không dính thành cụm ma.
      commitPendingMeaningfulClause()
      phraseTracker.resetAll()
      return
    }

    if let decision {
      applyCommit(
        decision: decision,
        rawInput: word,
        transformed: word,
        appBundleId: appBundleId,
        typoCorrectionApplied: false,
        needsRecovery: false,
        correctedTo: nil,
        keepsPhraseContext: keepsPhraseContext
      )
    }
  }

  private func applyCommit(
    decision: SpellDecision,
    rawInput: String,
    transformed: String,
    appBundleId: String?,
    typoCorrectionApplied: Bool,
    needsRecovery: Bool,
    correctedTo: String? = nil,
    keepsPhraseContext: Bool = true
  ) {
    rotateIfNeeded()
    counters.wordsTotal += 1

    let rawToken = rawInput.nfcDictionaryToken
    let vnToken = transformed.nfcDictionaryToken
    let trackPerToken = !needsRecovery

    var isMeaningfulVn: Bool? = nil
    if case .keepVietnamese = decision, trackPerToken {
      let dictionary = AutocorrectDictionary.shared
      if !dictionary.isLoaded { dictionary.warmUp() }  // đang trên `queue`, không phải event tap
      let meaningfulHit = !vnToken.isEmpty
        && !vnToken.contains(" ")
        && LexiconManager.shared.isMeaningfulVietnameseSyllable(vnToken)
      isMeaningfulVn = meaningfulHit
      if meaningfulHit,
         let recorded = meaningful.recordWord(vnToken, isMeaningful: { _ in true }) {
        meaningfulClause.append(recorded)
        meaningful.recordClausePrefix(&meaningfulClause) { dictionary.phraseFrequency($0) }
        markPersonalUsageDirty()
      } else {
        commitPendingMeaningfulClause()
      }
    } else {
      commitPendingMeaningfulClause()
    }

    switch decision {
    case .keepVietnamese:
      counters.wordsKeptVietnamese += 1
      if trackPerToken, !vnToken.isEmpty {
        // Streak giữ mọi từ để `PersonalDictMiner` phát hiện từ mới ngoài từ điển.
        counters.vnKeepStreak[vnToken, default: 0] += 1
        if Self.isStatVietnameseWord(vnToken, prevalidatedMeaningful: isMeaningfulVn) {
          counters.vnWordCounts[vnToken, default: 0] += 1
          phraseTracker.recordVietnamese(token: vnToken, into: &counters, prevalidated: true)
        } else {
          phraseTracker.resetVietnamese()
        }
      } else {
        phraseTracker.resetVietnamese()
      }
      phraseTracker.resetEnglish()
    case .restoreRawEnglish:
      counters.wordsRestoredEnglish += 1
      if trackPerToken, !rawToken.isEmpty {
        // Streak giữ mọi từ khôi phục để `PersonalDictMiner` đề xuất thêm từ mới (vd `docker`).
        counters.enRestoreStreak[rawToken, default: 0] += 1
        if Self.isStatEnglishWord(rawToken) {
          counters.enWordCounts[rawToken, default: 0] += 1
          phraseTracker.recordEnglish(token: rawToken, into: &counters)
        } else {
          phraseTracker.resetEnglish()
        }
      } else {
        phraseTracker.resetEnglish()
      }
      phraseTracker.resetVietnamese()
    case .keepRaw:
      counters.wordsKeptRaw += 1
      if trackPerToken, !rawToken.isEmpty, Self.isStatEnglishWord(rawToken) {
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

    if !keepsPhraseContext {
      commitPendingMeaningfulClause()
      phraseTracker.resetAll()
    }

    if typoCorrectionApplied {
      counters.typoCorrectionsApplied += 1
      if let correctedTo, !rawInput.isEmpty {
        counters.typoCorrectionLog[Self.typoLogKey(raw: rawInput, corrected: correctedTo), default: 0] += 1
        if typoBook.recordApplied(raw: rawInput, word: correctedTo) {
          refreshTrustedTypos()
        }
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
      let today = WeekId.isoWeekday()
      var days = counters.appLanguageDays[app] ?? []
      if !days.contains(today) { days.append(today) }
      counters.appLanguageDays[app] = days
    }

    trimCurrentCounters()

    scheduleFlush()
  }

  func trimCurrentCounters() {
    trimDict(&counters.vnWordCounts, max: 500)
    trimDict(&counters.enWordCounts, max: 500)
    trimDict(&counters.vnKeepStreak, max: 500)
    trimDict(&counters.enRestoreStreak, max: 500)
    trimDict(&counters.vnPhraseCounts2, max: 300)
    trimDict(&counters.vnPhraseCounts3, max: 300)
    trimDict(&counters.vnPhraseCounts4, max: 200)
    trimDict(&counters.enPhraseCounts2, max: 300)
    trimDict(&counters.enPhraseCounts3, max: 300)
    trimDict(&counters.typoCorrectionLog, max: 300)
  }

  private func trimDict(_ dict: inout [String: Int], max: Int) {
    dict.trimTop(to: max) { $0.value > $1.value }
  }

  func scheduleFlush() {
    pendingFlushItem?.cancel()
    let item = DispatchWorkItem { [weak self] in self?.flushNow(commitClause: false) }
    pendingFlushItem = item
    queue.asyncAfter(deadline: .now() + 10, execute: item)
  }

  /// Lưu xuống đĩa. Khi gọi từ hẹn giờ nghỉ 10s (`commitClause: false`), chụp bản sao có
  /// gồm mệnh đề đang mở mà KHÔNG xoá `meaningfulClause` để người dùng nghĩ giữa câu không bị
  /// đứt cụm; khi đóng phiên / `flushSynchronously()` (`commitClause: true`) thì chốt hẳn.
  func flushNow(commitClause: Bool = false) {
    if commitClause {
      commitPendingMeaningfulClause()
    }
    store.saveCurrentWeek(counters)
    store.saveModel(meaningfulSnapshotWithPendingClause(), name: Self.meaningfulModelName)
    store.saveModel(typoBook, name: Self.typoBookModelName)
  }

  private func appendToPendingSuggestions(
    _ new: [PendingDictSuggestion],
    completion: ((Int) -> Void)? = nil
  ) {
    DispatchQueue.main.async {
      var pending = Defaults[.pendingDictSuggestions]
      let existingIds = Set(pending.map { $0.id })
      for s in new where !existingIds.contains(s.id) {
        pending.append(s)
      }
      Defaults[.pendingDictSuggestions] = pending
      completion?(pending.count)
    }
  }
}
