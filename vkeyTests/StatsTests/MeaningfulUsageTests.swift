import Defaults
import XCTest

@testable import vkey

/// 5.3: thống kê từ / cụm có nghĩa nhiều tuần + nhật ký tự sửa.
final class MeaningfulUsageModelTests: XCTestCase {
  private let dict: Set<String> = ["thành", "phố", "hồ", "chí", "minh", "tôi"]
  private func meaningful(_ w: String) -> Bool { dict.contains(w) }

  func testRecordsWordsAndTwoThreeSyllablePhrases() {
    var m = MeaningfulUsageModel()
    var recent: [String] = []
    for w in ["thành", "phố", "hồ", "chí", "minh"] {
      m.record(w, recent: &recent, isMeaningful: meaningful)
    }
    XCTAssertEqual(m.words["thành"], 1)
    XCTAssertEqual(m.phrases["thành phố"], 1)
    XCTAssertEqual(m.phrases["hồ chí minh"], 1)
    XCTAssertEqual(m.phrases["phố hồ chí"], 1)
    XCTAssertNil(m.phrases["thành phố hồ chí"], "tối đa 3 âm tiết")
  }

  func testNonDictionaryWordBreaksTheChain() {
    var m = MeaningfulUsageModel()
    var recent: [String] = []
    for w in ["thành", "xyzzz", "phố"] {
      m.record(w, recent: &recent, isMeaningful: meaningful)
    }
    XCTAssertNil(m.words["xyzzz"])
    XCTAssertNil(m.phrases["thành phố"], "từ không có nghĩa cắt cụm")
    XCTAssertEqual(m.words["phố"], 1)
  }

  func testNormalizesCase() {
    var m = MeaningfulUsageModel()
    var recent: [String] = []
    m.record("Thành", recent: &recent, isMeaningful: meaningful)
    m.record("PHỐ", recent: &recent, isMeaningful: meaningful)
    XCTAssertEqual(m.phrases["thành phố"], 1)
  }

  func testWeeklyDecayAndDrop() {
    var m = MeaningfulUsageModel(words: ["tôi": 10, "phố": 0.22], decayedWeekId: "2026-W48")
    m.decay(toWeek: "2026-W48")
    XCTAssertEqual(m.words["tôi"], 10, "cùng tuần: không suy giảm")
    m.decay(toWeek: "2026-W49")
    XCTAssertEqual(m.words["tôi"]!, 8, accuracy: 1e-9)
    XCTAssertNil(m.words["phố"], "dưới ngưỡng thì bỏ")
    m.decay(toWeek: "2026-W51")
    XCTAssertEqual(m.words["tôi"]!, 8 * 0.64, accuracy: 1e-9, "hai tuần = ×0.8²")
    XCTAssertEqual(m.decayedWeekId, "2026-W51")
  }

  func testFirstDecayOnlyMarksWeek() {
    var m = MeaningfulUsageModel(words: ["tôi": 3])
    m.decay(toWeek: "2026-W49")
    XCTAssertEqual(m.words["tôi"], 3)
    XCTAssertEqual(m.decayedWeekId, "2026-W49")
  }

  func testWeeksBetweenAcrossYear() {
    XCTAssertEqual(MeaningfulUsageModel.weeksBetween("2026-W53", "2027-W01"), 1, "2026 có 53 tuần ISO")
    XCTAssertEqual(MeaningfulUsageModel.weeksBetween("2025-W52", "2026-W01"), 1)
    XCTAssertEqual(MeaningfulUsageModel.weeksBetween("2026-W10", "2026-W14"), 4)
    XCTAssertNil(MeaningfulUsageModel.weeksBetween("rác", "2026-W14"))
  }

  func testRemoveWordAlsoDropsItsPhrases() {
    var m = MeaningfulUsageModel(
      words: ["thành": 3, "phố": 3], phrases: ["thành phố": 3, "hồ chí minh": 2])
    m.remove("phố")
    XCTAssertNil(m.words["phố"])
    XCTAssertNil(m.phrases["thành phố"])
    XCTAssertEqual(m.phrases["hồ chí minh"], 2)
    m.remove("Hồ Chí Minh")
    XCTAssertNil(m.phrases["hồ chí minh"])
  }

  func testMergeTakesMaxAndPersonalUsageRounds() {
    var a = MeaningfulUsageModel(words: ["tôi": 2], phrases: ["thành phố": 5.4])
    a.merge(MeaningfulUsageModel(words: ["tôi": 7, "phố": 0.5], phrases: ["thành phố": 1]))
    XCTAssertEqual(a.words["tôi"], 7)
    XCTAssertEqual(a.phrases["thành phố"], 5.4)
    let p = a.personalUsage()
    XCTAssertEqual(p.phrases["thành phố"], 5)
    XCTAssertNil(p.words["phố"], "điểm < 1 không vào tín hiệu")
  }

  func testTrimKeepsHighestScores() {
    var m = MeaningfulUsageModel()
    var recent: [String] = []
    // Vượt ngưỡng cắt (max + max/4) bằng âm tiết giả.
    let n = MeaningfulUsageModel.maxWords + MeaningfulUsageModel.maxWords / 4 + 1
    m.words = Dictionary(uniqueKeysWithValues: (0..<n).map { ("w\($0)", Double($0)) })
    m.record("tôi", recent: &recent, isMeaningful: meaningful)
    XCTAssertLessThanOrEqual(m.words.count, MeaningfulUsageModel.maxWords)
    XCTAssertNotNil(m.words["w\(n - 1)"], "giữ mục điểm cao")
  }

  func testWeekBucketDecodesWithoutTypoLog() throws {
    let json = #"{"weekId":"2026-W49","weekEnd":"2026-12-07T00:00:00Z","wordsTotal":3}"#
    let bucket = try JSONDecoder.statsConfigured.decode(WeekBucket.self, from: Data(json.utf8))
    XCTAssertEqual(bucket.typoCorrectionLog, [:])
    XCTAssertEqual(bucket.wordsTotal, 3)
  }
}

final class MeaningfulUsageStatisticsTests: XCTestCase {
  private var stats: UsageStatistics!
  private var tmpDir: URL!

  override func setUp() {
    super.setUp()
    AutocorrectDictionary.shared.warmUp()
    tmpDir = URL(fileURLWithPath: NSTemporaryDirectory())
      .appendingPathComponent("vkey-meaningful-\(UUID().uuidString)", isDirectory: true)
    stats = UsageStatistics(storageDir: tmpDir, isSecureInput: { false })
    Defaults[.statisticsEnabled] = true
  }

  override func tearDown() {
    stats = nil
    try? FileManager.default.removeItem(at: tmpDir)
    Defaults[.statisticsEnabled] = true
    super.tearDown()
  }

  private func commit(_ words: [String], decision: SpellDecision = .keepVietnamese) {
    for w in words {
      stats.recordCommit(decision: decision, rawInput: w, transformed: w, appBundleId: nil)
    }
  }

  func testRecordsMeaningfulPhrasesAndPersists() throws {
    for _ in 0..<3 { commit(["thành", "phố", "hà", "nội"]) }
    stats.flushSynchronously()
    let top = stats.meaningfulTopPhrases(minScore: 2)
    XCTAssertTrue(top.contains { $0.word == "thành phố" && $0.count == 3 })
    XCTAssertTrue(top.contains { $0.word == "hà nội" })

    stats.rebuildPersonalUsageNow()
    XCTAssertEqual(stats.personalUsage().phrases["thành phố"], 3)

    let file = tmpDir.appendingPathComponent("models/meaningful-usage.json")
    XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), "lưu ở thư mục con models/")
    let reloaded = UsageStatistics(storageDir: tmpDir, isSecureInput: { false })
    XCTAssertTrue(reloaded.meaningfulTopPhrases(minScore: 2).contains { $0.word == "thành phố" })
  }

  func testOnlyKeptVietnameseIsCounted() {
    commit(["thành", "phố"], decision: .correctTypo("phố"))
    commit(["text", "book"], decision: .restoreRawEnglish("x"))
    stats.flushSynchronously()
    XCTAssertTrue(stats.meaningfulTopPhrases(minScore: 0.5).isEmpty)
  }

  func testDisabledStatisticsRecordsNothing() {
    Defaults[.statisticsEnabled] = false
    commit(["thành", "phố", "thành", "phố"])
    stats.flushSynchronously()
    XCTAssertTrue(stats.meaningfulTopPhrases(minScore: 0.5).isEmpty)
    XCTAssertEqual(stats.personalUsage(), .empty)
  }

  func testClearAllWipesModel() {
    commit(["thành", "phố", "thành", "phố"])
    stats.flushSynchronously()
    stats.clearAll()
    XCTAssertTrue(stats.meaningfulTopPhrases(minScore: 0.5).isEmpty)
  }

  func testRemoveEntry() {
    for _ in 0..<3 { commit(["thành", "phố"]) }
    stats.removeMeaningfulEntry("thành phố")
    stats.flushSynchronously()
    XCTAssertFalse(stats.meaningfulTopPhrases(minScore: 0.5).contains { $0.word == "thành phố" })
  }

  func testTypoLogAndUndo() {
    for _ in 0..<2 {
      stats.recordCommit(
        decision: .correctTypo("không"), rawInput: "khoongg", transformed: "khôngg",
        appBundleId: nil, typoCorrectionApplied: true, needsRecovery: true, correctedTo: "không")
    }
    stats.flushSynchronously()
    XCTAssertEqual(stats.typoCorrectionLogThisWeek(),
                   [.init(raw: "khoongg", corrected: "không", count: 2)])
    XCTAssertEqual(stats.currentWeekSummary().typoCorrectionsApplied, 2)

    stats.recordTypoUndo(raw: "khoongg", corrected: "không")
    stats.flushSynchronously()
    XCTAssertEqual(stats.typoCorrectionLogThisWeek().first?.count, 1)
    XCTAssertEqual(stats.currentWeekSummary().typoCorrectionsApplied, 1)

    stats.removeTypoLogEntry(raw: "khoongg", corrected: "không")
    stats.flushSynchronously()
    XCTAssertTrue(stats.typoCorrectionLogThisWeek().isEmpty)
  }
}
