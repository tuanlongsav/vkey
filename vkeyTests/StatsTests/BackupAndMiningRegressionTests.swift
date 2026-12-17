import Defaults
import Foundation
import VKeyCore
import XCTest

@testable import vkey

/// Test hồi quy cho Giai đoạn 5a (B1 Xuất/Nhập Cài đặt, B2 StatsStore/tuần đã đóng/decay,
/// B3 bất đồng bộ UI + thuật toán PersonalDictMiner / MeaningfulUsageModel / TypoBookModel / SuggestionService).
final class BackupAndMiningRegressionTests: XCTestCase {

  private func makeTempDir() throws -> URL {
    let dir = FileManager.default.temporaryDirectory
      .appendingPathComponent("vkey-b123-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
  }

  // MARK: - B1: Xuất/Nhập Cài đặt & đồng bộ AppState

  func testStatsIndentedExportRoundTripsThroughLoadFrom() throws {
    let dir = try makeTempDir()
    defer { try? FileManager.default.removeItem(at: dir) }

    let week = WeekBucket(
      weekId: "2026-W40",
      wordsTotal: 12,
      vnWordCounts: ["nhà": 7, "cửa": 5],
      enWordCounts: ["swift": 3],
      appCounts: ["com.apple.TextEdit": 12]
    )
    let export = UserDataExport(
      typingMethod: TypingMethods.VNI.rawValue,
      allowedZWJF: true,
      typoCorrectionExceptions: ["suuwar"],
      meaningfulUsage: MeaningfulUsageModel(words: ["nhà": 5], phrases: ["nhà cửa": 4], decayedWeekId: "2026-W40"),
      typoBook: TypoBookModel(
        entries: [TypoBookModel.key(raw: "nhaf", word: "nhà"): .init(applied: 2, missed: 1, undone: 0)],
        decayedWeekId: "2026-W40"),
      statistics: [week]
    )

    let fileURL = dir.appendingPathComponent("vkey-backup.json")
    let data = try JSONEncoder.statsIndented.encode(export)
    try data.write(to: fileURL, options: .atomic)

    let loaded = try UserDataMigration.loadFrom(fileURL)
    XCTAssertEqual(loaded.typingMethod, TypingMethods.VNI.rawValue)
    XCTAssertEqual(loaded.allowedZWJF, true)
    XCTAssertEqual(loaded.statistics?.count, 1)
    XCTAssertEqual(loaded.statistics?.first?.vnWordCounts["nhà"], 7)
    XCTAssertEqual(loaded.meaningfulUsage?.phrases["nhà cửa"], 4)
    XCTAssertEqual(loaded.typoBook?.entries.count, 1)
  }

  func testImportExportCapsTypoCorrectionExceptionsAtMaxCount() {
    let snap = DefaultsSnapshot(.typoCorrectionExceptions, .typoUndoOnce)
    defer { snap.restore() }

    Defaults[.typoCorrectionExceptions] = []
    Defaults[.typoUndoOnce] = []

    let overLimit = (0..<(TypoCorrectionExceptions.maxCount + 40)).map { "tu\($0)" }
    let export = UserDataExport(typoCorrectionExceptions: overLimit, typoUndoOnce: [])
    UserDataMigration.importExport(export, replaceLists: true)

    XCTAssertEqual(Defaults[.typoCorrectionExceptions].count, TypoCorrectionExceptions.maxCount)
    XCTAssertEqual(Defaults[.typoCorrectionExceptions].last, "tu\(TypoCorrectionExceptions.maxCount + 39)")
  }

  func testAppStateSyncFromDefaultsUpdatesPublishedProperties() {
    let snap = DefaultsSnapshot(.typingMethod, .allowedZWJF)
    defer { snap.restore() }

    Defaults[.typingMethod] = .Telex
    Defaults[.allowedZWJF] = false
    let state = AppState()
    XCTAssertEqual(state.typingMethod, .Telex)
    XCTAssertEqual(state.allowedZWJF, false)

    Defaults[.typingMethod] = .VNI
    Defaults[.allowedZWJF] = true
    state.syncFromDefaults()

    XCTAssertEqual(state.typingMethod, .VNI)
    XCTAssertEqual(state.allowedZWJF, true)
  }

  func testRestoreFromBackupMergeVsReplaceOnIsolatedStore() throws {
    let dir = try makeTempDir()
    defer { try? FileManager.default.removeItem(at: dir) }

    let stats = UsageStatistics(storageDir: dir, isSecureInput: { false })
    let currentId = WeekId.current()

    let initial = WeekBucket(
      weekId: currentId,
      wordsTotal: 10,
      vnWordCounts: ["tôi": 6],
      enWordCounts: ["code": 4]
    )
    XCTAssertEqual(stats.restoreFromBackup([initial], replace: true), 1)

    let incoming = WeekBucket(
      weekId: currentId,
      wordsTotal: 5,
      vnWordCounts: ["tôi": 2, "bạn": 3]
    )
    XCTAssertEqual(stats.restoreFromBackup([incoming], replace: false), 1)
    let mergedSummary = stats.currentWeekSummary()
    XCTAssertEqual(mergedSummary.wordsTotal, 15, "chế độ gộp phải cộng dồn tuần hiện tại")
    XCTAssertEqual(
      Dictionary(uniqueKeysWithValues: mergedSummary.topVietnameseWords.map { ($0.word, $0.count) })["tôi"],
      8)
    XCTAssertEqual(
      Dictionary(uniqueKeysWithValues: mergedSummary.topVietnameseWords.map { ($0.word, $0.count) })["bạn"],
      3)

    // Chế độ thay thế ghi đè hoàn toàn
    XCTAssertEqual(stats.restoreFromBackup([incoming], replace: true), 1)
    XCTAssertEqual(stats.currentWeekSummary().wordsTotal, 5)

    // Kiểm tra MeaningfulUsageModel & TypoBookModel chế độ gộp vs thay thế
    stats.restoreMeaningfulUsage(
      MeaningfulUsageModel(words: ["nhà": 4], phrases: ["nhà cửa": 3], decayedWeekId: currentId),
      replace: true)
    stats.restoreMeaningfulUsage(
      MeaningfulUsageModel(words: ["cửa": 5], phrases: ["bàn ghế": 2], decayedWeekId: currentId),
      replace: false)
    let mergedMeaningful = stats.meaningfulUsageForExport()
    XCTAssertEqual(mergedMeaningful.words["nhà"], 4)
    XCTAssertEqual(mergedMeaningful.words["cửa"], 5)

    stats.restoreMeaningfulUsage(
      MeaningfulUsageModel(words: ["cửa": 2], phrases: [:], decayedWeekId: currentId),
      replace: true)
    XCTAssertNil(stats.meaningfulUsageForExport().words["nhà"])
    XCTAssertEqual(stats.meaningfulUsageForExport().words["cửa"], 2)

    let k1 = TypoBookModel.key(raw: "nhaf", word: "nhà")
    let k2 = TypoBookModel.key(raw: "cuwar", word: "cửa")
    stats.restoreTypoBook(
      TypoBookModel(entries: [k1: .init(applied: 2, missed: 1, undone: 0)], decayedWeekId: currentId),
      replace: true)
    stats.restoreTypoBook(
      TypoBookModel(entries: [k2: .init(applied: 1, missed: 2, undone: 0)], decayedWeekId: currentId),
      replace: false)
    XCTAssertEqual(stats.typoBookForExport().entries.count, 2)

    stats.restoreTypoBook(
      TypoBookModel(entries: [k2: .init(applied: 1, missed: 2, undone: 0)], decayedWeekId: currentId),
      replace: true)
    XCTAssertEqual(stats.typoBookForExport().entries.count, 1)
    XCTAssertNil(stats.typoBookForExport().entries[k1])
  }

  // MARK: - B2: StatsModels / StatsStore / Backup tuần đã đóng / Decay lùi giờ

  func testWeekBucketRejectsUsageSummaryAndEmptyJSON() throws {
    let summary = UsageSummary(
      weekId: "2026-W10",
      weekEnd: Date(timeIntervalSince1970: 1_773_000_000),
      wordsTotal: 20,
      wordsKeptVietnamese: 15,
      wordsRestoredEnglish: 5,
      wordsKeptRaw: 0,
      wordsSuggested: 0,
      smartSwitchFires: 1,
      typoCorrectionsApplied: 2,
      topVietnameseWords: [WordCount(word: "tôi", count: 10)],
      topEnglishWords: [WordCount(word: "swift", count: 5)],
      topApps: [WordCount(word: "com.apple.Notes", count: 20)],
      promotedToAllow: [],
      promotedToKeep: []
    )
    let summaryData = try JSONEncoder.statsIndented.encode(summary)
    XCTAssertThrowsError(
      try JSONDecoder.statsConfigured.decode(WeekBucket.self, from: summaryData),
      "WeekBucket không được nuốt JSON UsageSummary với các bảng từ rỗng")

    let emptyData = Data("{}".utf8)
    XCTAssertThrowsError(
      try JSONDecoder.statsConfigured.decode(WeekBucket.self, from: emptyData),
      "WeekBucket không được chấp nhận JSON rỗng {}")
  }

  func testStatisticsExportPayloadDecodesLegacyV1AndHandlesDuplicateWords() throws {
    let json = """
    {
      "schemaVersion": 1,
      "exportedAt": "2026-03-10T10:00:00Z",
      "statistics": [
        {
          "weekId": "2026-W10",
          "weekEnd": "2026-03-15T23:59:59Z",
          "wordsTotal": 30,
          "wordsKeptVietnamese": 20,
          "wordsRestoredEnglish": 10,
          "wordsKeptRaw": 0,
          "wordsSuggested": 0,
          "smartSwitchFires": 2,
          "typoCorrectionsApplied": 1,
          "topVietnameseWords": [
            {"word": "nhà", "count": 7},
            {"word": "nhà", "count": 3}
          ],
          "topEnglishWords": [{"word": "xcode", "count": 10}],
          "topApps": [{"word": "com.apple.dt.Xcode", "count": 30}],
          "promotedToAllow": [],
          "promotedToKeep": []
        }
      ]
    }
    """
    let decoded = try JSONDecoder.statsConfigured.decode(UserDataExport.self, from: Data(json.utf8))
    let bucket = try XCTUnwrap(decoded.statistics?.first)
    XCTAssertEqual(bucket.weekId, "2026-W10")
    XCTAssertEqual(bucket.vnWordCounts["nhà"], 10, "phải cộng dồn mục trùng thay vì crash")
    XCTAssertEqual(bucket.enWordCounts["xcode"], 10)
    XCTAssertEqual(bucket.appCounts["com.apple.dt.Xcode"], 30)
  }

  func testClosedWeekLifecycleExportRestoreAndHistoricalSummaries() throws {
    let dir1 = try makeTempDir()
    let dir2 = try makeTempDir()
    defer {
      try? FileManager.default.removeItem(at: dir1)
      try? FileManager.default.removeItem(at: dir2)
    }

    let store1 = StatsStore(storageDir: dir1, maxWeeksRetained: 4)
    let closedBucket = WeekBucket(
      weekId: "2025-W10",
      wordsTotal: 42,
      wordsKeptVietnamese: 30,
      wordsRestoredEnglish: 12,
      vnWordCounts: ["việt": 18, "nam": 12],
      enWordCounts: ["swift": 12],
      appCounts: ["com.apple.Notes": 42]
    )
    store1.closeWeek(closedBucket, nextWeekId: "2025-W11")

    let currentBucket = WeekBucket(weekId: WeekId.current(), wordsTotal: 5, vnWordCounts: ["hôm": 5])
    let exported = store1.allWeekBucketsForExport(current: currentBucket)
    let exportedClosed = try XCTUnwrap(exported.first { $0.weekId == "2025-W10" })
    XCTAssertEqual(exportedClosed.vnWordCounts["việt"], 18, "xuất tuần đã đóng phải giữ top từ VN")
    XCTAssertEqual(exportedClosed.enWordCounts["swift"], 12)
    XCTAssertEqual(exportedClosed.appCounts["com.apple.Notes"], 42)

    // Khôi phục sang kho mới → historicalSummaries() & diagnosticReport() phải thấy đầy đủ tuần đã đóng
    let stats2 = UsageStatistics(storageDir: dir2, isSecureInput: { false })
    XCTAssertEqual(stats2.restoreFromBackup(exported, replace: true), 2)

    let historical = stats2.historicalSummaries()
    XCTAssertEqual(historical.map(\.weekId), ["2025-W10"])
    XCTAssertEqual(historical.first?.wordsTotal, 42)
    XCTAssertEqual(historical.first?.topVietnameseWords.first?.word, "việt")

    // Gộp (replace: false) thêm dữ liệu vào đúng tuần đã đóng 2025-W10 phải cộng dồn
    let extraClosed = WeekBucket(
      weekId: "2025-W10",
      wordsTotal: 8,
      wordsKeptVietnamese: 8,
      vnWordCounts: ["việt": 5, "hoa": 3]
    )
    XCTAssertEqual(stats2.restoreFromBackup([extraClosed], replace: false), 1)
    let mergedHistorical = stats2.historicalSummaries()
    XCTAssertEqual(mergedHistorical.first?.wordsTotal, 50)
    let mergedTopVN = Dictionary(
      uniqueKeysWithValues: (mergedHistorical.first?.topVietnameseWords ?? []).map { ($0.word, $0.count) })
    XCTAssertEqual(mergedTopVN["việt"], 23)
    XCTAssertEqual(mergedTopVN["hoa"], 3)

    let diag = stats2.diagnosticReport()
    XCTAssertFalse(diag.contains("(decode failed)"), "diagnosticReport phải đọc được tuần đã đóng sau restore")
    XCTAssertTrue(diag.contains("2025-W10.json"))

    // Kiểm tra pruneOldWeeks sau khi khôi phục quá maxWeeksRetained (4) tuần đã đóng
    let manyWeeks = (1...6).map { i in
      WeekBucket(weekId: String(format: "2025-W%02d", i), wordsTotal: i)
    }
    _ = stats2.restoreFromBackup(manyWeeks, replace: false)
    XCTAssertEqual(stats2.historicalSummaries().count, 4, "restoreFromBackup phải tỉa về đúng maxWeeksRetained")
  }

  func testDecayIgnoresBackwardClock() {
    var meaningful = MeaningfulUsageModel(
      words: ["nhà": 10], phrases: ["nhà cửa": 8], decayedWeekId: "2026-W50")
    meaningful.decay(toWeek: "2026-W48")
    XCTAssertEqual(meaningful.words["nhà"], 10)
    XCTAssertEqual(meaningful.phrases["nhà cửa"], 8)
    XCTAssertEqual(meaningful.decayedWeekId, "2026-W50", "đồng hồ lùi không được lùi mốc decayedWeekId")

    let key = TypoBookModel.key(raw: "nhaf", word: "nhà")
    var book = TypoBookModel(
      entries: [key: .init(applied: 4, missed: 2, undone: 0)],
      decayedWeekId: "2026-W50")
    book.decay(toWeek: "2026-W48")
    XCTAssertEqual(book.entries[key]?.applied, 4)
    XCTAssertEqual(book.entries[key]?.missed, 2)
    XCTAssertEqual(book.decayedWeekId, "2026-W50")
  }

  // MARK: - B3: PersonalDictMiner / TypoBookModel / MeaningfulUsageModel / Async UI / SuggestionService

  func testLooksLikeKeyboardMashingMatchesReferenceLevenshtein() {
    let enDict = [
      "docker", "kubernetes", "swift", "python", "cursor",
      "xcode", "github", "window", "keyboard", "monitor",
      "network", "system", "update", "backup", "memory",
    ]
    var byLen: [Int: [String]] = [:]
    for w in enDict { byLen[w.count, default: []].append(w) }

    func naiveIsMash(_ word: String) -> Bool {
      if word.count > 18 { return true }
      let vowels: Set<Character> = ["a", "e", "i", "o", "u", "y"]
      guard word.lowercased().contains(where: { vowels.contains($0) }) else { return true }
      let maxDist = max(2, word.count / 4)
      for len in max(1, word.count - maxDist)...(word.count + maxDist) {
        for c in byLen[len] ?? [] {
          if StringDistance.levenshtein(word, c) <= maxDist { return false }
        }
      }
      return true
    }

    let probes = [
      "dockr", "dockers", "swft", "swiftt", "pythno", "kubernets",
      "asdfghjkl", "bcdfgh", "qwertyuiopasdfghjklz", "xzv", "githb",
      "mnotior", "netwrk", "zzzzzaaaa", "bkup", "cursro", "memroy",
    ]
    for word in probes {
      XCTAssertEqual(
        PersonalDictMiner.looksLikeKeyboardMashing(word, enWordsByLen: byLen),
        naiveIsMash(word),
        "mismatch cho '\(word)'")
    }
  }

  func testTypoBookSelectiveRebuildFlag() {
    var book = TypoBookModel()
    XCTAssertFalse(book.recordApplied(raw: "nhaf", word: "nhà"), "chưa có missed → chưa trusted")
    XCTAssertFalse(book.recordApplied(raw: "nhaf", word: "nhà"))
    XCTAssertTrue(book.recordMissed(raw: "nhaf", word: "nhà"), "đủ applied+missed >= 3 & missed > 0 → thành trusted")
    XCTAssertTrue(book.recordApplied(raw: "nhaf", word: "nhà"), "mục đang trusted tăng evidence → cần cập nhật")
    XCTAssertTrue(book.recordUndone(raw: "nhaf", word: "nhà"), "rớt khỏi trusted → cần cập nhật")
    XCTAssertFalse(book.recordApplied(raw: "nhaf", word: "nhà"), "đã có undone → không còn trusted")
    XCTAssertFalse(book.remove(raw: "nhaf", word: "nhà"), "xoá mục không trusted → không đổi trustedPairs")

    XCTAssertFalse(book.recordMissed(raw: "cuwar", word: "cửa"))
    XCTAssertFalse(book.recordMissed(raw: "cuwar", word: "cửa"))
    XCTAssertTrue(book.recordMissed(raw: "cuwar", word: "cửa"))
    XCTAssertTrue(book.remove(raw: "cuwar", word: "cửa"), "xoá mục đang trusted → phải rebuild")
  }

  func testMeaningfulUsageTrimPrefersContentPhrases() {
    var model = MeaningfulUsageModel()
    // Tạo vượt trần maxPhrases = 6000: 1 cụm hư từ điểm 2.0 và 6000 cụm thực từ điểm 2.0
    model.phrases["của các"] = 2.0
    for i in 0..<MeaningfulUsageModel.maxPhrases {
      model.phrases["từ\(i) ghép\(i)"] = 2.0
    }
    model.trimIfNeeded(force: true)
    XCTAssertEqual(model.phrases.count, MeaningfulUsageModel.maxPhrases)
    XCTAssertNil(model.phrases["của các"], "cụm hư từ cùng điểm phải bị loại trước cụm thực từ (×1.15)")
  }

  func testAsyncDashboardFeedbackAndRemoveCallbacksRunOnMain() throws {
    let dir = try makeTempDir()
    defer { try? FileManager.default.removeItem(at: dir) }

    let snap = DefaultsSnapshot(.pendingDictSuggestions, .userDenyWords)
    defer { snap.restore() }
    Defaults[.pendingDictSuggestions] = []

    let stats = UsageStatistics(storageDir: dir, isSecureInput: { false })
    _ = stats.restoreFromBackup([
      WeekBucket(
        weekId: WeekId.current(),
        wordsTotal: 8,
        vnWordCounts: ["nhà": 8],
        enWordCounts: ["swift": 3]
      ),
    ], replace: true)

    let dashExp = expectation(description: "loadDashboardSnapshot")
    stats.loadDashboardSnapshot { snapshot in
      XCTAssertTrue(Thread.isMainThread)
      XCTAssertEqual(snapshot.summary.wordsTotal, 8)
      dashExp.fulfill()
    }

    let feedbackExp = expectation(description: "performWeeklyFeedbackAsync")
    stats.performWeeklyFeedbackAsync { summary, _ in
      XCTAssertTrue(Thread.isMainThread)
      XCTAssertEqual(summary.wordsTotal, 8)
      feedbackExp.fulfill()
    }

    let removeExp = expectation(description: "removeTopEntry")
    stats.removeTopEntry(word: "nhà", category: .vietnamese) {
      XCTAssertTrue(Thread.isMainThread)
      removeExp.fulfill()
    }

    wait(for: [dashExp, feedbackExp, removeExp], timeout: 5.0)
    let after = stats.currentWeekSummary()
    XCTAssertFalse(after.topVietnameseWords.contains { $0.word == "nhà" })
  }

  func testSuggestionServiceWithoutDeadArraysWorksConsistently() {
    let service = SuggestionService(lexiconManager: .shared)
    service.warmUp()
    let suggestions = service.suggest(word: "nguyeenx", limit: 5)
    XCTAssertFalse(suggestions.isEmpty)
    XCTAssertEqual(service.uniqueFoldedMatch(for: "khong"), nil, "có nhiều từ cùng dạng gập dấu 'khong'")
  }
}
