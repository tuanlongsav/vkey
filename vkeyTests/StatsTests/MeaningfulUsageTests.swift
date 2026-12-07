import Defaults
import XCTest

@testable import VKeyCore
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
    XCTAssertEqual(WeekId.weeksBetween("2026-W53", "2027-W01"), 1, "2026 có 53 tuần ISO")
    XCTAssertEqual(WeekId.weeksBetween("2025-W52", "2026-W01"), 1)
    XCTAssertEqual(WeekId.weeksBetween("2026-W10", "2026-W14"), 4)
    XCTAssertNil(WeekId.weeksBetween("rác", "2026-W14"))
  }

  func testRecordsDictionaryFourSyllablePhraseOnly() {
    var m = MeaningfulUsageModel()
    var recent: [String] = []
    let dict4: Set<String> = ["thành", "phố", "hồ", "chí", "minh", "động", "vật", "có", "vú"]
    for w in ["động", "vật", "có", "vú", "thành", "phố", "hồ", "chí"] {
      m.record(w, recent: &recent, isMeaningful: { dict4.contains($0) },
               isDictionaryPhrase: { $0 == ["động", "vật", "có", "vú"] })
    }
    XCTAssertEqual(m.phrases["động vật có vú"], 1, "cụm 4 âm tiết có trong từ điển được ghi")
    XCTAssertNil(m.phrases["thành phố hồ chí"], "cụm 4 âm tiết ngoài từ điển không ghi")
  }

  func testRemoveMatchesBothOldAndNewToneStyles() {
    var m = MeaningfulUsageModel(
      words: ["hòa": 2, "hoà": 3, "bình": 5],
      phrases: ["hòa bình": 2, "hoà bình": 3, "thành phố": 4]
    )
    m.remove("hòa bình")
    XCTAssertNil(m.phrases["hòa bình"])
    XCTAssertNil(m.phrases["hoà bình"])
    XCTAssertEqual(m.phrases["thành phố"], 4)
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

  func testRecordClausePrefixRetainsEnoughTailForFourSyllablePhrase() {
    var m = MeaningfulUsageModel()
    let dict4: Set<[String]> = [
      ["thành", "phố"], ["hà", "nội"], ["việt", "nam"],
      ["học", "sinh"], ["môn", "toán"], ["động", "vật", "có", "vú"],
    ]
    let freq: ([String]) -> Int = { dict4.contains($0) ? 400 : 0 }
    // 10 âm tiết đầu thành 5 cụm 2 âm tiết + 3 âm tiết lẻ đang mở cho cụm 4 âm tiết "động vật có vú".
    var clause = ["thành", "phố", "hà", "nội", "việt", "nam", "học", "sinh", "môn", "toán", "động", "vật", "có"]
    m.recordClausePrefix(&clause, maxBufferedWords: 12, phraseFrequency: freq)
    XCTAssertGreaterThanOrEqual(clause.count, 3, "phải giữ lại ≥ 3 âm tiết cuối để không cắt cụm 4 âm tiết")
    XCTAssertEqual(Array(clause.suffix(3)), ["động", "vật", "có"])
    clause.append("vú")
    m.recordClause(clause, phraseFrequency: freq)
    XCTAssertEqual(m.phrases["động vật có vú"], 1)
    XCTAssertEqual(m.phrases["thành phố"], 1)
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

  func testUnmarkedVietnameseWordsRecordWithoutPhantomPhrasesAndRespectSentenceBoundaries() {
    // Mô phỏng gõ thật: "học sinh giỏi." rồi "ngày mai"
    stats.recordCommit(decision: .keepVietnamese, rawInput: "hocj", transformed: "học", appBundleId: nil)
    stats.recordUnmarkedCommit(word: "sinh", appBundleId: nil, hasVietnameseLeftContext: true)
    stats.recordCommit(decision: .keepVietnamese, rawInput: "gioir", transformed: "giỏi",
                       appBundleId: nil, keepsPhraseContext: false)
    stats.recordCommit(decision: .keepVietnamese, rawInput: "ngayf", transformed: "ngày", appBundleId: nil)
    stats.recordUnmarkedCommit(word: "mai", appBundleId: nil, hasVietnameseLeftContext: true)
    stats.flushSynchronously()
    stats.rebuildPersonalUsageNow()

    let usage = stats.personalUsage()
    XCTAssertEqual(usage.words["sinh"], 1, "âm tiết không dấu phải được ghi")
    XCTAssertEqual(usage.words["mai"], 1)
    XCTAssertEqual(usage.phrases["học sinh"], 1, "cụm con từ điển trong đoạn 3 âm tiết được ghi")
    XCTAssertEqual(usage.phrases["học sinh giỏi"], 1, "đoạn DP 3 âm tiết có nghĩa được ghi")
    XCTAssertNil(usage.phrases["học giỏi"], "không được đẻ cụm ma khi đi qua âm tiết không dấu")
    XCTAssertNil(usage.phrases["giỏi ngày"], "dấu câu phải cắt chuỗi cụm, không ghép xuyên câu")
    XCTAssertEqual(usage.phrases["ngày mai"], 1)
  }

  func testDPClauseSegmentationEliminatesCrossBoundaryAndFunctionGlue() {
    // Mệnh đề 1: "tôi đã đi học sinh giỏi môn toán."
    for w in ["tôi", "đã", "đi", "học"] {
      stats.recordCommit(decision: .keepVietnamese, rawInput: w, transformed: w, appBundleId: nil)
    }
    stats.recordUnmarkedCommit(word: "sinh", appBundleId: nil, hasVietnameseLeftContext: true)
    for w in ["giỏi", "môn"] {
      stats.recordCommit(decision: .keepVietnamese, rawInput: w, transformed: w, appBundleId: nil)
    }
    stats.recordCommit(decision: .keepVietnamese, rawInput: "toans", transformed: "toán",
                       appBundleId: nil, keepsPhraseContext: false)

    // Mệnh đề 2: mảnh thuần hư từ ("của các là một.") lặp 3 lần không được lọt vào cụm có nghĩa.
    for _ in 0..<3 {
      for w in ["của", "các", "là"] {
        stats.recordCommit(decision: .keepVietnamese, rawInput: w, transformed: w, appBundleId: nil)
      }
      stats.recordCommit(decision: .keepVietnamese, rawInput: "mootj", transformed: "một",
                         appBundleId: nil, keepsPhraseContext: false)
    }
    stats.flushSynchronously()
    stats.rebuildPersonalUsageNow()

    let usage = stats.personalUsage()
    XCTAssertEqual(usage.phrases["học sinh giỏi"], 1)
    XCTAssertEqual(usage.phrases["học sinh"], 1)
    XCTAssertEqual(usage.phrases["môn toán"], 1)
    XCTAssertNil(usage.phrases["giỏi môn"], "DP không được ghi cặp xuyên ranh giới hai cụm từ điển")
    XCTAssertNil(usage.phrases["tôi đã"], "không ghi cặp OOV kết thúc bằng hư từ")
    XCTAssertNil(usage.phrases["đã đi"], "không ghi cặp OOV bắt đầu bằng hư từ")
    XCTAssertNil(usage.phrases["của các"], "không ghi cặp OOV thuần hư từ")

    let displayed = stats.meaningfulTopPhrases(minScore: 1, limit: 50)
    XCTAssertFalse(displayed.contains { $0.word == "là một" }, "tab Thống kê ẩn cụm toàn hư từ")
    XCTAssertFalse(displayed.contains { $0.word == "của các" })
  }

  func testNegativeFeedbackOnTypoUndoWeakensHabitAndProtectsIntendedWord() {
    var model = MeaningfulUsageModel(
      words: ["tương": 5, "tự": 5],
      phrases: ["tương tự": 4.0]
    )
    model.recordCorrectionRejected(
      leftWord: "tương", shownBefore: "tựu", corrected: "tự",
      isMeaningful: { $0 == "tương" || $0 == "tựu" }
    )
    XCTAssertEqual(model.phrases["tương tự"]!, 2.8, accuracy: 1e-9, "cụm bị từ chối giảm còn ×0.7")
    XCTAssertEqual(model.phrases["tương tựu"], 1.0, "cụm người dùng chủ ý gõ được cộng bằng chứng")
  }

  func testNonCommitFlushAndReadQueriesDoNotSeverOpenClause() {
    // Gõ dở "an toàn ", mở tab Thống kê / hẹn giờ lưu 10s (`flushNow(commitClause: false)`),
    // rồi gõ nốt "dữ liệu." — cụm 4 âm tiết "an toàn dữ liệu" vẫn phải được nhận diện trọn vẹn.
    stats.recordUnmarkedCommit(word: "an", appBundleId: nil, hasVietnameseLeftContext: false)
    stats.recordCommit(decision: .keepVietnamese, rawInput: "toanf", transformed: "toàn", appBundleId: nil)

    _ = stats.meaningfulTopPhrases(minScore: 1)
    _ = stats.meaningfulUsageForExport()
    stats.queue.sync { stats.flushNow(commitClause: false) }

    stats.recordCommit(decision: .keepVietnamese, rawInput: "duwx", transformed: "dữ", appBundleId: nil)
    stats.recordCommit(decision: .keepVietnamese, rawInput: "lieeuj", transformed: "liệu",
                       appBundleId: nil, keepsPhraseContext: false)
    stats.flushSynchronously()
    stats.rebuildPersonalUsageNow()

    XCTAssertEqual(stats.personalUsage().phraseCount(["an", "toàn", "dữ", "liệu"]), 1,
                   "lưu định kỳ 10s và hàm đọc không được cắt mệnh đề đang gõ dở")
  }

  func testPersonalDictMinerSkipsEnVnReferenceWords() {
    let snap = DefaultsSnapshot(.useEnVnReference)
    Defaults[.useEnVnReference] = true
    EnVnReference.shared.load(en2vn: ["abide": ["tuân theo"]], vn2en: nil)
    defer {
      snap.restore()
      LexiconManager.shared.reload()
    }

    let personal = LexiconManager.PersonalDictionary(allow: [], deny: [], denyCanonical: [], keep: [])
    let suggestions = PersonalDictMiner.computePendingSuggestions(
      enRestoreStreak: ["abide": 8, "dockers": 8],
      vnKeepStreak: [:],
      personal: personal,
      threshold: 5
    )
    XCTAssertFalse(suggestions.contains { $0.word == "abide" },
                   "từ đã biết trong en_vn_mapping không được đề xuất thêm vào userAllowWords")
    XCTAssertTrue(suggestions.contains { $0.word == "dockers" })
  }

  func testBreakPhraseContextAndNonDictionaryWordsCutPhraseChain() {
    stats.recordCommit(decision: .keepVietnamese, rawInput: "thanhf", transformed: "thành", appBundleId: nil)
    stats.breakPhraseContext()
    stats.recordCommit(decision: .keepVietnamese, rawInput: "phoos", transformed: "phố", appBundleId: nil)
    stats.recordUnmarkedCommit(word: "asdfghj", appBundleId: nil, hasVietnameseLeftContext: true)
    stats.recordCommit(decision: .keepVietnamese, rawInput: "nhaf", transformed: "nhà", appBundleId: nil)
    stats.flushSynchronously()
    stats.rebuildPersonalUsageNow()

    let usage = stats.personalUsage()
    XCTAssertNil(usage.phrases["thành phố"], "breakPhraseContext phải cắt chuỗi")
    XCTAssertNil(usage.phrases["phố nhà"], "từ rác ngoài từ điển phải cắt chuỗi")
    XCTAssertNil(usage.words["asdfghj"], "từ rác không được vào thống kê có nghĩa")
  }

  func testUnmarkedPureEnglishRecordsEnglishStatsAndSmartSwitch() {
    // Dùng từ có trong cả từ điển nhúng lẫn gói cập nhật để chạy tất định kể cả khi offline.
    stats.recordUnmarkedCommit(word: "about", appBundleId: "com.microsoft.VSCode",
                               hasVietnameseLeftContext: false)
    stats.recordUnmarkedCommit(word: "email", appBundleId: "com.microsoft.VSCode",
                               hasVietnameseLeftContext: false)
    stats.flushSynchronously()

    let summary = stats.currentWeekSummary()
    XCTAssertTrue(summary.topEnglishWords.contains { $0.word == "about" })
    XCTAssertTrue(summary.topEnglishWords.contains { $0.word == "email" })
    let enPhrases = stats.aggregatedTopEnglishPhrases(minWords: 2, maxWords: 3, threshold: 1)
    XCTAssertTrue(enPhrases.contains { $0.word == "about email" })
  }

  func testPersonalAllowAsciiWordStaysEnglishInStatsAndPhrases() {
    let snap = DefaultsSnapshot(.personalDictionaryEnabled, .userAllowWords)
    defer { snap.restore() }
    Defaults[.personalDictionaryEnabled] = true
    Defaults[.userAllowWords] = ["docker"]

    XCTAssertTrue(UsageStatistics.isCleanTopWord("docker", category: .english))
    XCTAssertFalse(UsageStatistics.isCleanTopWord("docker", category: .vietnamese))
    XCTAssertFalse(PhraseTracker.isMeaningfulVietnamesePhrase(["cái", "docker"]))
  }

  func testAggregatedWeeklyPhrasesHidePureFunctionPhrases() {
    // Cụm tiếng Anh thuần hư từ (`with this`, `out of`) bị ẩn khỏi thống kê tuần khi bật lọc
    // mặc định (nhưng vẫn xác nhận có mặt khi `excludePureFunction: false`), còn cụm có thực từ
    // (`out of memory`, `of memory`) vẫn được giữ.
    for _ in 0..<3 {
      stats.recordUnmarkedCommit(word: "with", appBundleId: nil, hasVietnameseLeftContext: false)
      stats.recordUnmarkedCommit(word: "this", appBundleId: nil, hasVietnameseLeftContext: false)
      stats.breakPhraseContext()
      stats.recordUnmarkedCommit(word: "out", appBundleId: nil, hasVietnameseLeftContext: false)
      stats.recordUnmarkedCommit(word: "of", appBundleId: nil, hasVietnameseLeftContext: false)
      stats.recordUnmarkedCommit(word: "memory", appBundleId: nil, hasVietnameseLeftContext: false)
      stats.breakPhraseContext()
    }
    // Cụm tiếng Việt thuần hư từ (`là một`) bị ẩn khỏi đề xuất macro / thống kê tuần,
    // còn cụm thực từ (`học sinh`) vẫn giữ.
    for _ in 0..<3 {
      stats.recordCommit(decision: .keepVietnamese, rawInput: "laf", transformed: "là", appBundleId: nil)
      stats.recordCommit(decision: .keepVietnamese, rawInput: "mootj", transformed: "một", appBundleId: nil)
      stats.breakPhraseContext()
      stats.recordCommit(decision: .keepVietnamese, rawInput: "hocj", transformed: "học", appBundleId: nil)
      stats.recordCommit(decision: .keepVietnamese, rawInput: "sinh", transformed: "sinh", appBundleId: nil)
      stats.breakPhraseContext()
    }
    stats.flushSynchronously()

    let rawEnPhrases = stats.aggregatedTopEnglishPhrases(
      minWords: 2, maxWords: 3, threshold: 2, excludePureFunction: false)
    XCTAssertTrue(rawEnPhrases.contains { $0.word == "with this" })
    XCTAssertTrue(rawEnPhrases.contains { $0.word == "out of" })

    let enPhrases = stats.aggregatedTopEnglishPhrases(minWords: 2, maxWords: 3, threshold: 2)
    XCTAssertFalse(enPhrases.contains { $0.word == "with this" })
    XCTAssertFalse(enPhrases.contains { $0.word == "out of" })
    XCTAssertTrue(enPhrases.contains { $0.word == "out of memory" })
    XCTAssertTrue(enPhrases.contains { $0.word == "of memory" })

    let vnPhrases = stats.aggregatedTopVietnamesePhrases(minWords: 2, maxWords: 3, threshold: 2)
    XCTAssertFalse(vnPhrases.contains { $0.word == "là một" })
    XCTAssertTrue(vnPhrases.contains { $0.word == "học sinh" })
  }

  func testDeniedVietnameseWordBlockedEvenWhenInKeepOrAllowWithDifferentToneStyle() {
    let snap = DefaultsSnapshot(.personalDictionaryEnabled, .userAllowWords, .userKeepWords, .userDenyWords)
    defer { snap.restore() }
    Defaults[.personalDictionaryEnabled] = true
    Defaults[.userAllowWords] = ["khỏe"]
    Defaults[.userKeepWords] = ["sara"]
    Defaults[.userDenyWords] = ["khoẻ", "sara"]

    for _ in 0..<3 {
      stats.recordCommit(decision: .keepVietnamese, rawInput: "suwcs", transformed: "sức", appBundleId: nil)
      stats.recordCommit(decision: .keepVietnamese, rawInput: "khoer", transformed: "khỏe", appBundleId: nil)
      stats.breakPhraseContext()
      stats.recordCommit(decision: .keepVietnamese, rawInput: "banj", transformed: "bạn", appBundleId: nil)
      stats.recordCommit(decision: .keepVietnamese, rawInput: "sara", transformed: "sara", appBundleId: nil)
      stats.breakPhraseContext()
    }
    stats.flushSynchronously()

    let summary = stats.currentWeekSummary()
    XCTAssertFalse(summary.topVietnameseWords.contains { $0.word == "khỏe" })
    XCTAssertFalse(summary.topVietnameseWords.contains { $0.word == "sara" })
    let vnPhrases = stats.aggregatedTopVietnamesePhrases(minWords: 2, maxWords: 3, threshold: 2)
    XCTAssertFalse(vnPhrases.contains { $0.word == "sức khỏe" })
    XCTAssertFalse(vnPhrases.contains { $0.word == "bạn sara" })
  }
}
