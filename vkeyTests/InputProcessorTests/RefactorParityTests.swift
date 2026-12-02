import Defaults
import XCTest

@testable import VKeyCore
@testable import vkey

/// 6.0 GĐ1a — ghim hành vi TRƯỚC khi gom helper (DRY) và tách lõi. Mỗi giá trị
/// kỳ vọng ở đây đo trên v5.3; đổi một dòng nghĩa là đổi hành vi.
final class RefactorParityTests: SpellResetTestCase {
  private var snapshot: DefaultsSnapshot?

  override func setUp() {
    super.setUp()
    snapshot = DefaultsSnapshot(
      .statisticsEnabled, .macroEnabled, .autoCapitalizeEnabled, .typoCorrectionExceptions,
      .autoTypoCorrection, .unknownSyllablePolicy)
    Defaults[.statisticsEnabled] = false
    Defaults[.typoCorrectionExceptions] = []
    Defaults.reset(.autoTypoCorrection)
    _ = EventSimulator.drainRecordedOutputForTests()
  }

  override func tearDown() {
    _ = EventSimulator.drainRecordedOutputForTests()
    snapshot?.restore()
    super.tearDown()
  }

  // MARK: - Họ hàm chuẩn hoá chuỗi

  private let nfdTieng = "Tie\u{0302}\u{0301}ng"  // "Tiếng" dạng NFD

  func testDictionaryTokenTrimsAndLowercasesButKeepsForm() {
    XCTAssertEqual("  Được\n".normalizedDictionaryToken, "được")
    // Không chuẩn hoá NFC: giữ nguyên số scalar của dạng NFD.
    let token = " \(nfdTieng) ".normalizedDictionaryToken
    XCTAssertEqual(token.unicodeScalars.count, 7)
    XCTAssertEqual(token, "tiếng")
  }

  func testNFCLowercasedVariants() {
    // TypoCorrector (cũ `TypoCorrector.normalize`): lowercase + NFC, KHÔNG trim.
    let typo = "  \(nfdTieng) ".nfcLowercased
    XCTAssertEqual(typo.unicodeScalars.map(\.value), Array("  tiếng ".unicodeScalars.map(\.value)))
    // Autocorrect + Meaningful (cũ `*.normalize`): trim + lowercase + NFC.
    let s = "\t\(nfdTieng)\n".nfcDictionaryToken
    XCTAssertEqual(s.unicodeScalars.map(\.value), Array("tiếng".unicodeScalars.map(\.value)))
    XCTAssertEqual("ĐƯỢC".nfcDictionaryToken, "được")
  }

  func testVietnameseFolded() {
    XCTAssertEqual("Đường".vietnameseFolded, "duong")
    XCTAssertEqual("đ".vietnameseFolded, "d")
    XCTAssertEqual("NGHIÊNG".vietnameseFolded, "nghieng")
    XCTAssertEqual(nfdTieng.vietnameseFolded, "tieng")
  }

  func testHasVietnameseDiacritic() {
    XCTAssertTrue(VietnameseText.hasDiacritic("Đi"))
    XCTAssertTrue(VietnameseText.hasDiacritic("ƯỚC"))
    XCTAssertFalse(VietnameseText.hasDiacritic("ban"))
    // Tra theo Character trên chuỗi gốc: dạng NFD vẫn so khớp vì Character so tương đương chuẩn tắc.
    XCTAssertTrue(VietnameseText.hasDiacritic(nfdTieng))
  }

  func testIsASCIIAlphabeticWord() {
    XCTAssertTrue("Hello".isASCIIAlphabeticWord)
    XCTAssertFalse("".isASCIIAlphabeticWord)
    XCTAssertFalse("abc1".isASCIIAlphabeticWord)
    XCTAssertFalse("đi".isASCIIAlphabeticWord)
  }

  // MARK: - Tạo engine theo kiểu gõ

  func testEngineFollowsTypingMethod() {
    let p = InputProcessor(method: .Telex)
    XCTAssertTrue(p.engine is Telex)
    p.changeTypingMethod(newMethod: .VNI)
    XCTAssertTrue(p.engine is VNI)
    XCTAssertTrue(InputProcessor(method: .VNI).engine is VNI)
    XCTAssertEqual(
      KeySpaceCorrector.typed(Array("tieengs"), method: .Telex, env: .current), "tiếng")
    XCTAssertEqual(
      KeySpaceCorrector.typed(Array("tie61ng"), method: .VNI, env: .current), "tiếng")
  }

  // MARK: - Chuỗi phát ở phím kết từ (qua bộ ghi của EventSimulator)

  private func typed(_ keys: String, app: String = "") -> InputProcessor {
    let p = InputProcessor(method: .Telex)
    p.changeActiveApp(app)
    p.newWord()
    for c in keys { p.push(char: c) }
    return p
  }

  /// `.restoreRaw` ngoài AX: Option+⌫ (xoá cả từ) rồi gõ lại phím thô + ký tự kết từ.
  func testRestoreRawEmitsOptionBackspaceThenRawText() {
    let p = typed("ARM")
    XCTAssertTrue(p.applySpellDecisionAndAdvance(endingChar: " ", swallowEndingChar: true))
    XCTAssertEqual(
      EventSimulator.drainRecordedOutputForTests(),
      [.optionBackspace, .string("ARM ")])
  }

  /// `.restoreRaw` trên app axDirect (Spotlight): đi qua `sendTypedReplacement`.
  func testRestoreRawOnAXDirectAppEmitsReplacement() {
    let p = typed("ARM", app: "com.apple.Spotlight")
    XCTAssertTrue(p.applySpellDecisionAndAdvance(endingChar: " ", swallowEndingChar: true))
    XCTAssertEqual(
      EventSimulator.drainRecordedOutputForTests(),
      [.replacement(backspaceCount: 2, text: "ARM ", strategy: .axDirect, normalizeToNFC: true)])
  }

  /// `.restoreRaw` không nuốt ký tự kết từ (dấu câu đi tiếp tới app).
  func testRestoreRawWithoutSwallowingEndingChar() {
    let p = typed("ARM")
    XCTAssertTrue(p.applySpellDecisionAndAdvance(endingChar: ".", swallowEndingChar: false))
    XCTAssertEqual(
      EventSimulator.drainRecordedOutputForTests(),
      [.optionBackspace, .string("ARM")])
  }

  /// `.replace` (tự sửa gõ lặp): một lần thay thế, kèm dấu cách đã nuốt.
  func testReplaceEmitsSingleReplacement() {
    let p = typed("khoongg")
    XCTAssertTrue(p.applySpellDecisionAndAdvance(endingChar: " ", swallowEndingChar: true))
    XCTAssertEqual(
      EventSimulator.drainRecordedOutputForTests(),
      [.replacement(backspaceCount: 5, text: "ông ", strategy: .hybrid(backspaceDelayMicroseconds: 800), normalizeToNFC: true)])
  }

  /// Gõ thường (không qua phím kết từ): mỗi phím đổi dấu phát một thay thế.
  func testPlainTypingEmitsReplacementPerMarkKey() {
    let p = InputProcessor(method: .Telex)
    p.changeActiveApp("com.apple.TextEdit")
    p.newWord()
    for code: UInt16 in [17, 34, 14, 14, 45, 5, 1] {  // t i e e n g s
      let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: true)!
      event.flags = []
      _ = p.handleEvent(event: event)
    }
    XCTAssertEqual(
      EventSimulator.drainRecordedOutputForTests(),
      [
        .replacement(backspaceCount: 1, text: "ê", strategy: .batch, normalizeToNFC: true),
        .replacement(backspaceCount: 3, text: "ếng", strategy: .hybrid(backspaceDelayMicroseconds: 800), normalizeToNFC: true),
      ])
  }

  // MARK: - Mã tuần ISO

  private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
    var c = DateComponents()
    c.year = y; c.month = m; c.day = d; c.hour = h
    return Calendar(identifier: .gregorian).date(from: c)!
  }

  func testISOWeekIdIncludingLongYears() {
    XCTAssertEqual(WeekId.string(for: date(2026, 12, 3)), "2026-W49")
    XCTAssertEqual(WeekId.string(for: date(2026, 12, 31)), "2026-W53", "2026 có 53 tuần ISO")
    XCTAssertEqual(WeekId.string(for: date(2027, 1, 3)), "2026-W53", "CN 3/1/2027 vẫn thuộc tuần 53")
    XCTAssertEqual(WeekId.string(for: date(2027, 1, 4)), "2027-W01")
    XCTAssertEqual(WeekId.string(for: date(2021, 1, 1)), "2020-W53")
    XCTAssertEqual(WeekId.string(for: date(2024, 12, 30)), "2025-W01")
    XCTAssertEqual(WeekId.string(for: date(2026, 1, 5)), "2026-W02")
    XCTAssertEqual(WeekId.current(), WeekId.string(for: Date()))
  }

  func testEndOfISOWeekIsSundayNight() {
    var c = DateComponents()
    c.year = 2027; c.month = 1; c.day = 3; c.hour = 23; c.minute = 59; c.second = 59
    let sunday = Calendar(identifier: .gregorian).date(from: c)!
    XCTAssertEqual(WeekId.endOfWeek(containing: date(2026, 12, 31)), sunday)
    XCTAssertEqual(WeekId.endOfWeek(containing: date(2026, 12, 28, 0)), sunday)
  }

  func testWeeksBetweenAndValidity() {
    XCTAssertEqual(WeekId.weeksBetween("2026-W53", "2027-W01"), 1)
    XCTAssertEqual(WeekId.weeksBetween("2020-W53", "2021-W01"), 1)
    XCTAssertEqual(WeekId.weeksBetween("2026-W01", "2027-W01"), 53)
    XCTAssertNil(WeekId.weeksBetween("2026-53", "2027-W01"))
    XCTAssertTrue(WeekId.isValid("2026-W53"))
    XCTAssertFalse(WeekId.isValid("2026-W5"))
  }

  // MARK: - Khoảng cách chuỗi

  func testLevenshtein() {
    XCTAssertEqual(StringDistance.levenshtein("", ""), 0)
    XCTAssertEqual(StringDistance.levenshtein("abc", ""), 3)
    XCTAssertEqual(StringDistance.levenshtein("kitten", "sitting"), 3)
    XCTAssertEqual(StringDistance.levenshtein("tieng", "tiengs"), 1)
    XCTAssertEqual(StringDistance.levenshtein("được", "duoc"), 3)
  }
}
