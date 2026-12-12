import Defaults
import XCTest

@testable import VKeyCore
@testable import vkey

/// 6.4: sửa chữ CÓ THẬT lạc cụm theo thói quen (`tương tựu` → "tương tự") và quy tắc ⌫
/// hoàn tác hai lần mới vào "Chữ không tự sửa" (`suuwar` từng bị cấm sửa sau một lần ⌫).
final class RealWordHabitCorrectionTests: SpellResetTestCase {
  private var snapshot: DefaultsSnapshot?

  override func setUp() {
    super.setUp()
    snapshot = DefaultsSnapshot(
      .typoCorrectionExceptions, .typoUndoOnce, .didMigrateTypoUndoOnce, .autoTypoCorrection,
      .statisticsEnabled, .realWordHabitCorrection, .autoCapitalizeEnabled)
    Defaults[.typoCorrectionExceptions] = []
    Defaults[.typoUndoOnce] = []
    Defaults.reset(.autoTypoCorrection)
    Defaults.reset(.realWordHabitCorrection)
    Defaults[.statisticsEnabled] = false
    Defaults[.autoCapitalizeEnabled] = false
    AutocorrectDictionary.shared.warmUp()
  }

  override func tearDown() {
    snapshot?.restore()
    super.tearDown()
  }

  private static let spaceKey: UInt16 = 49
  private static let deleteKey: UInt16 = 51

  @discardableResult
  private func press(_ p: InputProcessor, _ code: UInt16) -> Unmanaged<CGEvent>? {
    let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: true)!
    event.flags = []
    return p.handleEvent(event: event)
  }

  /// Hành động khi xuống `keys` sau `context`, với thói quen `personal` (thay cho thống kê
  /// thật của máy).
  private func action(
    _ keys: String, after context: [String], personal: PersonalUsage,
    habitSetting: Bool = true
  ) -> CommitAction {
    let p = InputProcessor(method: .Telex)
    p.newWord()
    for w in context {
      for c in w { p.push(char: c) }
      press(p, Self.spaceKey)
    }
    p.newWord(keepContext: true)
    for c in keys { p.push(char: c) }
    let evaluation = CommitPolicy.evaluate(
      word: p.wordBuffer, method: .Telex, env: .current, leftContext: p.leftContext.words,
      typoSuppressed: false, engine: SpellDecisionEngine.shared, config: .currentFromDefaults,
      exceptions: TypoCorrectionExceptions.current,
      lookup: {
        var table = TypoCorrector.Lookup.current
        table.personal = personal
        table.realWordHabitCorrection = habitSetting
        return table
      },
      autoApplySuggestion: { true }, isEnglishWord: { LexiconManager.shared.isEnglishWord($0) })
    return evaluation?.action ?? .none
  }

  private let habit = PersonalUsage(phrases: ["tương tự": 4, "tương tựu": 2])

  // MARK: - Sửa chữ có thật theo thói quen

  func testRealWordOutOfPhraseIsCorrectedByHabit() {
    XCTAssertEqual(action("tuwju", after: ["tuwowng"], personal: habit), .replace("tự"))
    XCTAssertEqual(action("Tuwju", after: ["tuwowng"], personal: habit), .none, "hoa đầu do người gõ")
  }

  func testNeedsHabitAndSetting() {
    XCTAssertEqual(action("tuwju", after: ["tuwowng"], personal: .empty), .none, "không có thói quen")
    XCTAssertEqual(
      action("tuwju", after: ["tuwowng"], personal: PersonalUsage(phrases: ["tương tự": 2])), .none,
      "thói quen dưới ngưỡng")
    XCTAssertEqual(
      action("tuwju", after: ["tuwowng"], personal: PersonalUsage(phrases: ["tương tự": 3, "tương tựu": 3])),
      .none, "gõ cụm lỗi nhiều ngang cụm đúng: không đoán")
    XCTAssertEqual(action("tuwju", after: ["tuwowng"], personal: habit, habitSetting: false), .none)
  }

  func testRealWordInsidePhraseIsKept() {
    // "thành tựu" là cụm: không đụng dù người dùng hay gõ "thành tự…" gì khác.
    let p = PersonalUsage(phrases: ["thành tự": 9])
    XCTAssertEqual(action("tuwju", after: ["thanhf"], personal: p), .none)
    // Chữ đúng của cụm thói quen: không sửa.
    XCTAssertEqual(action("tuwj", after: ["tuwowng"], personal: habit), .none)
    // Khác dấu thanh: "cho tối" là chữ chủ ý, không đổi thành cụm quen "cho tôi".
    XCTAssertEqual(action("toois", after: ["cho"], personal: PersonalUsage(phrases: ["cho tôi": 20])), .none)
  }

  func testMarkSignature() {
    XCTAssertEqual(TypoCorrector.markSignature("tựu"), TypoCorrector.markSignature("tự"))
    XCTAssertNotEqual(TypoCorrector.markSignature("tối"), TypoCorrector.markSignature("tôi"))
    XCTAssertNotEqual(TypoCorrector.markSignature("đi"), TypoCorrector.markSignature("di"))
  }

  func testPureRule() {
    let freq = ["a": 400, "b": 400, "p": 400]
    let lookup = TypoCorrector.Lookup(
      frequency: { freq[$0] ?? 0 }, containsPhrase: { $0 == ["p", "a"] || $0 == ["p", "c"] },
      personal: PersonalUsage(phrases: ["p a": 5]))
    let ranked = TypoCorrector.rank(
      typedVariants: [("a", .dropKey), ("b", .dropKey)], leftContext: ["p"], lookup: lookup)
    XCTAssertEqual(
      TypoCorrector.realWordPhraseCorrection(original: "ax", ranked: { ranked }, leftContext: ["p"], lookup: lookup)?.word,
      "a")
    XCTAssertNil(
      TypoCorrector.realWordPhraseCorrection(original: "c", ranked: { ranked }, leftContext: ["p"], lookup: lookup),
      "chữ gõ ra đã thành cụm")
    XCTAssertEqual(lookup.personal.habitualNext["p"], ["a"])
    XCTAssertNil(PersonalUsage(phrases: ["p a": 2]).habitualNext["p"])
  }

  // MARK: - ⌫ hoàn tác hai lần

  /// Gõ, Space (tự sửa), ⌫ hoàn tác rồi Space chốt chữ thô (`keep`) — chỉ khi đó mới ghi nhận.
  private func typeAndUndo(_ keys: String, keep: Bool = true) -> InputProcessor {
    let p = InputProcessor(method: .Telex)
    p.newWord()
    for c in keys { p.push(char: c) }
    press(p, Self.spaceKey)
    XCTAssertNotNil(p.typoUndo.pending, "\(keys) phải được tự sửa")
    XCTAssertNil(press(p, Self.deleteKey))
    if keep { press(p, Self.spaceKey) }
    return p
  }

  func testOneUndoDoesNotBanTheWord() {
    let p = typeAndUndo("suuwar", keep: false)
    XCTAssertTrue(p.typoUndo.suppressed, "từ vừa hoàn tác không bị sửa lại ngay")
    press(p, Self.spaceKey)
    XCTAssertEqual(Defaults[.typoCorrectionExceptions], [])
    XCTAssertEqual(Defaults[.typoUndoOnce], ["suuwar"])
    // Lần gõ sau vẫn được sửa.
    let q = InputProcessor(method: .Telex)
    q.newWord()
    for c in "Suuwar" { q.push(char: c) }
    XCTAssertEqual(q.pendingCommitAction()?.action, .replace("Sửa"))
  }

  func testSecondUndoBansTheWord() {
    _ = typeAndUndo("suuwar")
    _ = typeAndUndo("suuwar")
    XCTAssertEqual(Defaults[.typoCorrectionExceptions], ["suuwar"])
    XCTAssertEqual(Defaults[.typoUndoOnce], [])
  }

  func testImportingPre64BackupDoesNotBanKeyRepeatTypos() {
    UserDataMigration.importExport(UserDataExport(typoCorrectionExceptions: ["suuwar", "vnd"]))
    XCTAssertEqual(Defaults[.typoCorrectionExceptions], ["vnd"])
    XCTAssertEqual(Defaults[.typoUndoOnce], ["suuwar"])
    // Bản sao lưu 6.4 giữ nguyên cả hai danh sách.
    Defaults[.typoCorrectionExceptions] = []
    Defaults[.typoUndoOnce] = []
    UserDataMigration.importExport(
      UserDataExport(typoCorrectionExceptions: ["khuung"], typoUndoOnce: ["cuuar"]))
    XCTAssertEqual(Defaults[.typoCorrectionExceptions], ["khuung"])
    XCTAssertEqual(Defaults[.typoUndoOnce], ["cuuar"])
  }

  func testMigrationMovesOnlyKeyRepeatTypos() {
    Defaults[.didMigrateTypoUndoOnce] = false
    Defaults[.typoCorrectionExceptions] = ["suuwar", "caaau", "vnd", "ddaaayf", "khuung", "hoocj"]
    TypoCorrectionExceptions.migrateToUndoOnce()
    XCTAssertEqual(Defaults[.typoCorrectionExceptions], ["vnd", "hoocj"], "chữ có thể do bấm “Không sửa nữa”")
    XCTAssertEqual(Defaults[.typoUndoOnce], ["suuwar", "caaau", "ddaaayf", "khuung"])
    // Chạy lại: không làm gì.
    Defaults[.typoCorrectionExceptions] = ["suuwar"]
    TypoCorrectionExceptions.migrateToUndoOnce()
    XCTAssertEqual(Defaults[.typoCorrectionExceptions], ["suuwar"])
  }

  func testRememberCleansUpTypoUndoOnce() {
    Defaults[.typoUndoOnce] = ["suuwar", "khuung"]
    TypoCorrectionExceptions.remember("SUUWAR")
    XCTAssertEqual(Defaults[.typoUndoOnce], ["khuung"])
    XCTAssertTrue(Defaults[.typoCorrectionExceptions].contains("suuwar"))
  }

  // MARK: - Thói quen không đếm trùng, không phân mảnh dấu cũ/mới, và học end-to-end

  func testNoDoubleCountingBigramAndTrigramInPersonalUsage() {
    // Gõ "tôi tương tự" 2 lần tạo cả "tôi tương tự": 2 lẫn "tương tự": 2 — vẫn dưới ngưỡng 3.
    let twoOnly = PersonalUsage(phrases: ["tương tự": 2, "tôi tương tự": 2])
    XCTAssertEqual(
      action("tuwju", after: ["tooi", "tuwowng"], personal: twoOnly), .none,
      "không được cộng trùng bigram + trigram để vượt ngưỡng 3")
  }

  func testPersonalUsageMatchesAcrossOldAndNewToneStyles() {
    // Thói quen ghi theo kiểu dấu cũ ("sức khỏe": 4) vẫn khớp khi người dùng gõ kiểu mới.
    let oldToneHabit = PersonalUsage(phrases: ["sức khỏe": 2, "sức khoẻ": 2])
    XCTAssertEqual(oldToneHabit.phraseCount(["sức", "khoẻ"]), 4)
    XCTAssertEqual(oldToneHabit.phraseCount(["sức", "khỏe"]), 4)
    XCTAssertTrue(oldToneHabit.habitualNextWords(after: "sức")?.contains("khoẻ") == true
      || oldToneHabit.habitualNextWords(after: "sức")?.contains("khỏe") == true)
  }

  func testPersonalHabitBreaksTieBetweenValidCompoundsOnlyAtThreshold() {
    // "hải quân" vs "hải quan": chỉ khi thói quen đạt ngưỡng (≥ 3) mới phá thế hoà.
    let weak = PersonalUsage(phrases: ["hải quân": 2])
    XCTAssertEqual(
      action("quaaan", after: ["hair"], personal: weak), .none,
      "2 lần chưa đủ ngưỡng thói quen → không tự đoán giữa hải quan / hải quân")

    let habitualQuan = PersonalUsage(phrases: ["hải quân": 4])
    XCTAssertEqual(
      action("quaaan", after: ["hair"], personal: habitualQuan), .replace("quân"),
      "thói quen ≥ 3 lần phá thế hoà sang 'hải quân'")

    let strongCustoms = PersonalUsage(phrases: ["hải quan": 10])
    XCTAssertEqual(
      action("quaaan", after: ["hair"], personal: strongCustoms), .replace("quan"),
      "thói quen đậm (≥ 10 lần) thắng cả chênh lệch collapseRun/dropDuplicate sang 'hải quan'")

    let both = PersonalUsage(phrases: ["hải quan": 10, "hải quân": 9])
    XCTAssertEqual(
      action("quaaan", after: ["hair"], personal: both), .none,
      "dùng cả hai cụm ngang nhau → không tự đoán")
  }

  func testUnmarkedHighFrequencyRealWordIsNotCorruptedByHabit() {
    // "công anh" / "công tay": "anh" và "tay" là từ không dấu tần suất cao, không được đổi
    // thành "công an" / "công ty" dù người dùng hay gõ cụm đó.
    let heavy = PersonalUsage(phrases: ["công an": 20, "công ty": 20])
    XCTAssertEqual(action("anh", after: ["coong"], personal: heavy), .none)
    XCTAssertEqual(action("tay", after: ["coong"], personal: heavy), .none)
  }

  func testEndToEndRealTypingLearnsUnmarkedPhrasesAndBreaksTie() {
    let stats = UsageStatistics.shared
    stats.clearAll()
    Defaults[.statisticsEnabled] = true
    defer {
      stats.clearAll()
      Defaults[.statisticsEnabled] = false
    }

    let p = InputProcessor(method: .Telex)
    let periodKey: UInt16 = 47
    let returnKey: UInt16 = 36
    func typeWordThenSpace(_ keys: String) {
      for c in keys { p.push(char: c) }
      press(p, Self.spaceKey)
    }

    // Gõ thật "hải quan." 10 lần ("quan" là âm tiết KHÔNG DẤU + dấu chấm ngắt câu) và
    // "học sinh" + Enter (kiểm cả ranh giới Enter và không ghép xuyên dòng).
    for _ in 0..<10 {
      p.newWord()
      typeWordThenSpace("hair")
      for c in "quan" { p.push(char: c) }
      press(p, periodKey)
    }
    typeWordThenSpace("hocj")
    for c in "sinh" { p.push(char: c) }
    press(p, returnKey)
    typeWordThenSpace("gioir")
    stats.flushSynchronously()
    stats.rebuildPersonalUsageNow()

    let usage = stats.personalUsage()
    XCTAssertEqual(usage.phraseCount(["hải", "quan"]), 10)
    XCTAssertEqual(usage.phraseCount(["quan", "hải"]), 0, "dấu chấm phải ngắt chuỗi cụm")
    XCTAssertEqual(usage.phraseCount(["học", "sinh"]), 1, "Enter vẫn ghi từ cuối dòng sạch")
    XCTAssertEqual(usage.phraseCount(["sinh", "giỏi"]), 0, "Enter phải ngắt chuỗi sang dòng mới")

    // Bây giờ gõ thật "hải quaaan" với thống kê thật (không mock): phải tự sửa thành "quan"!
    p.newWord()
    typeWordThenSpace("hair")
    for c in "quaaan" { p.push(char: c) }
    XCTAssertEqual(p.pendingCommitAction()?.action, .replace("quan"))
  }

  func testRetroCorrectionUsesPersonalHabitToBreakTie() {
    let freq = ["hải": 500, "hai": 500, "quan": 500]
    let lookup = TypoCorrector.Lookup(
      frequency: { freq[$0] ?? 0 },
      containsPhrase: { $0 == ["hải", "quan"] || $0 == ["hai", "quan"] },
      personal: PersonalUsage(phrases: ["hải quan": 6])
    )
    let ranked = TypoCorrector.rank(
      typedVariants: [("hải", .dropDuplicate), ("hai", .dropDuplicate)],
      leftContext: [], rightContext: "quan", lookup: lookup
    )
    XCTAssertEqual(ranked.best?.word, "hải")
    XCTAssertTrue(ranked.isConfident, "thói quen cụm cá nhân phá thế hoà giữa hai cụm từ điển khi sửa ngược")
  }

  func testEndToEndRealWordHabitCorrectionAndUndoNegativeFeedback() {
    let stats = UsageStatistics.shared
    stats.clearAll()
    Defaults[.statisticsEnabled] = true
    defer {
      stats.clearAll()
      Defaults[.statisticsEnabled] = false
    }

    let p = InputProcessor(method: .Telex)
    let periodKey: UInt16 = 47
    func typeSentence(_ words: [String]) {
      p.newWord()
      for (i, w) in words.enumerated() {
        for c in w { p.push(char: c) }
        press(p, i == words.count - 1 ? periodKey : Self.spaceKey)
      }
    }

    // 1. Gõ thật "tương tự." 4 lần qua toàn bộ ống InputProcessor → UsageStatistics → DP MeaningfulUsageModel.
    for _ in 0..<4 { typeSentence(["tuwowng", "tuwj"]) }
    stats.flushSynchronously()
    stats.rebuildPersonalUsageNow()
    XCTAssertEqual(stats.personalUsage().phraseCount(["tương", "tự"]), 4)

    // 2. Gõ thật "tương tuwju" + Space: phải tự sửa "tựu" → "tự" nhờ thói quen thật.
    p.newWord()
    for c in "tuwowng" { p.push(char: c) }
    press(p, Self.spaceKey)
    for c in "tuwju" { p.push(char: c) }
    XCTAssertEqual(p.pendingCommitAction()?.action, .replace("tự"))
    press(p, Self.spaceKey)
    XCTAssertNotNil(p.typoUndo.pending)

    // 3. Bấm ⌫ hoàn tác ngay rồi giữ chữ thô (Space): hồi tiếp âm giảm cụm "tương tự"
    // (4 → 2.8) và cộng "tương tựu" (+1).
    XCTAssertNil(press(p, Self.deleteKey))
    press(p, Self.spaceKey)
    stats.flushSynchronously()
    stats.rebuildPersonalUsageNow()
    let afterUndo = stats.personalUsage()
    XCTAssertLessThan(afterUndo.phraseCount(["tương", "tự"]), 4, "⌫ hoàn tác phải giảm điểm cụm bị từ chối")
    XCTAssertEqual(afterUndo.phraseCount(["tương", "tựu"]), 1, "⌫ hoàn tác phải ghi nhận cụm chủ ý 'tương tựu'")
  }

  func testEndToEndHabitBreaksTieOnNewlyAddedViwiktionaryCompound() {
    let stats = UsageStatistics.shared
    stats.clearAll()
    Defaults[.statisticsEnabled] = true
    let toneSnap = DefaultsSnapshot(.newStyleTonePlacement)
    defer {
      toneSnap.restore()
      stats.clearAll()
      Defaults[.statisticsEnabled] = false
    }

    let p = InputProcessor(method: .Telex)
    let periodKey: UInt16 = 47
    // Gõ "nước mặt." 6 lần (từ mới từ viwiktionary, đối lập với "nước mắt").
    for _ in 0..<6 {
      p.newWord()
      for c in "nuwowcs" { p.push(char: c) }
      press(p, Self.spaceKey)
      for c in "mawtj" { p.push(char: c) }
      press(p, periodKey)
    }
    stats.flushSynchronously()
    stats.rebuildPersonalUsageNow()
    XCTAssertEqual(stats.personalUsage().phraseCount(["nước", "mặt"]), 6)

    // Gõ "nước mawt" (thiếu phím dấu): thói quen phá thế hoà giữa "nước mắt" và "nước mặt" → "mặt"!
    p.newWord()
    for c in "nuwowcs" { p.push(char: c) }
    press(p, Self.spaceKey)
    for c in "mawt" { p.push(char: c) }
    XCTAssertEqual(p.pendingCommitAction()?.action, .replace("mặt"))
  }

  func testEndToEndSentenceDPDoesNotPolluteHabitsAcrossPhraseBoundaries() {
    let stats = UsageStatistics.shared
    stats.clearAll()
    Defaults[.statisticsEnabled] = true
    defer {
      stats.clearAll()
      Defaults[.statisticsEnabled] = false
    }

    let p = InputProcessor(method: .Telex)
    let periodKey: UInt16 = 47
    for _ in 0..<5 {
      p.newWord()
      for w in ["hocj", "sinh", "gioir", "moon"] {
        for c in w { p.push(char: c) }
        press(p, Self.spaceKey)
      }
      for c in "toans" { p.push(char: c) }
      press(p, periodKey)
    }
    stats.flushSynchronously()
    stats.rebuildPersonalUsageNow()

    let usage = stats.personalUsage()
    XCTAssertEqual(usage.phraseCount(["học", "sinh", "giỏi"]), 5)
    XCTAssertEqual(usage.phraseCount(["môn", "toán"]), 5)
    XCTAssertEqual(usage.phraseCount(["giỏi", "môn"]), 0, "không được học cặp rác xuyên ranh giới cụm")
    XCTAssertEqual(usage.phraseCount(["toán", "học"]), 0, "dấu chấm cắt ranh giới giữa hai câu")
  }

  func testEndToEndRetroCorrectionUndoDampensRejectedPhraseOnce() {
    let stats = UsageStatistics.shared
    stats.clearAll()
    Defaults[.statisticsEnabled] = true
    let retroSnap = DefaultsSnapshot(.phraseRetroCorrection)
    Defaults[.phraseRetroCorrection] = true
    defer {
      retroSnap.restore()
      stats.clearAll()
      Defaults[.statisticsEnabled] = false
    }

    let p = InputProcessor(method: .Telex)
    let periodKey: UInt16 = 47
    // Gõ "thành phố." 5 lần → điểm cụm "thành phố" = 5.0.
    for _ in 0..<5 {
      p.newWord()
      for c in "thanhf" { p.push(char: c) }
      press(p, Self.spaceKey)
      for c in "phoos" { p.push(char: c) }
      press(p, periodKey)
    }
    stats.flushSynchronously()
    stats.rebuildPersonalUsageNow()
    XCTAssertEqual(stats.personalUsage().phraseCount(["thành", "phố"]), 5)

    // Gõ "thnahf phooos" (sửa ngược CẢ HAI từ → "thành phố"), rồi bấm ⌫ ngay lập tức:
    // hồi tiếp âm chỉ giảm ĐÚNG 1 lần (5.0 × 0.7 = 3.5 → 4, không bị giảm 2 lần thành 2.45 → 2).
    p.newWord()
    for c in "thnahf" { p.push(char: c) }
    press(p, Self.spaceKey)
    for c in "phooos" { p.push(char: c) }
    press(p, Self.spaceKey)
    XCTAssertNotNil(p.typoUndo.pending?.previous)
    XCTAssertNil(press(p, Self.deleteKey))
    press(p, Self.spaceKey)
    stats.flushSynchronously()
    stats.rebuildPersonalUsageNow()

    let after = stats.meaningfulUsageForExport().phrases["thành phố"] ?? 0
    XCTAssertEqual(after, 3.5, accuracy: 1e-6, "sửa ngược cả hai từ khi ⌫ chỉ giảm nhẹ cụm đúng 1 lần (×0.7)")
  }

  func testPersonalHabitResolvesAmbiguousMissingToneNuocMat() {
    // Sau khi bổ sung thuật ngữ thật "nước mặt" từ viwiktionary, "nước" + "mawt" (thiếu dấu thanh)
    // có hai cụm hợp lệ ("nước mắt" / "nước mặt") nên mặc định trả phím thô; khi người dùng có
    // thói quen gõ một trong hai cụm đủ rõ, bộ tự sửa chọn đúng cụm quen dùng.
    XCTAssertEqual(action("mawt", after: ["nuwowcs"], personal: .empty), .restoreRaw("mawt"))
    XCTAssertEqual(
      action("mawt", after: ["nuwowcs"], personal: PersonalUsage(phrases: ["nước mắt": 5])),
      .replace("mắt"))
    XCTAssertEqual(
      action("mawt", after: ["nuwowcs"], personal: PersonalUsage(phrases: ["nước mặt": 4])),
      .replace("mặt"))
  }
}
