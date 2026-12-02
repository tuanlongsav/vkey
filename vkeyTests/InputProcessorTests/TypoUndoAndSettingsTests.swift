import Defaults
import XCTest

@testable import vkey

/// 5.3: ⌫ hoàn tác tự sửa, chữ không tự sửa, gom công tắc, vá B1–B3.
final class TypoUndoAndSettingsTests: SpellResetTestCase {
  private var snapshot: DefaultsSnapshot?

  override func setUp() {
    super.setUp()
    snapshot = DefaultsSnapshot(
      .typoCorrectionExceptions, .autoTypoCorrection, .suggestionEnabled,
      .autoApplyHighConfidenceSuggestion, .statisticsEnabled)
    Defaults[.typoCorrectionExceptions] = []
    Defaults.reset(.autoTypoCorrection)
    // Không phụ thuộc / không ghi vào thống kê thật của máy.
    Defaults[.statisticsEnabled] = false
  }

  override func tearDown() {
    snapshot?.restore()
    super.tearDown()
  }

  private static let spaceKey: UInt16 = 49
  private static let deleteKey: UInt16 = 51
  private static let aKey: UInt16 = 0

  private func press(_ p: InputProcessor, _ code: UInt16) -> Unmanaged<CGEvent>? {
    let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: true)!
    event.flags = []
    return p.handleEvent(event: event)
  }

  private func typedThenSpace(_ keys: String) -> InputProcessor {
    let p = InputProcessor(method: .Telex)
    p.newWord()
    for c in keys { p.push(char: c) }
    _ = press(p, Self.spaceKey)
    return p
  }

  // MARK: - ⌫ hoàn tác

  func testBackspaceRightAfterAutoCorrectUndoes() {
    let p = typedThenSpace("khoongg")
    XCTAssertEqual(
      p.pendingUndo,
      .init(shownBefore: "khoongg", rawKeys: "khoongg", corrected: "không", shownAfter: "không "),
      "engine dừng ở `ngg` nên màn hình là phím thô")

    XCTAssertNil(press(p, Self.deleteKey), "⌫ bị nuốt, vkey tự gửi thay thế")
    XCTAssertNil(p.pendingUndo)
    XCTAssertEqual(p.transformed.precomposedStringWithCanonicalMapping, "khoongg")
    XCTAssertEqual(String(p.keys), "khoongg")
    XCTAssertTrue(p.typoCorrectionSuppressed)
    XCTAssertEqual(Defaults[.typoCorrectionExceptions], ["khoongg"])
    if case .replace = p.pendingCommitAction()?.action { XCTFail("không được sửa lại từ vừa hoàn tác") }

    // Lần sau gõ lại đúng chuỗi phím đó: vẫn không tự sửa.
    let again = InputProcessor(method: .Telex)
    again.newWord()
    for c in "khoongg" { again.push(char: c) }
    if case .replace = again.pendingCommitAction()?.action { XCTFail("chữ đã hoàn tác không được sửa lại") }
  }

  func testUndoneUnknownWordIsKeptOnNextSpace() {
    // `cuaar` → "cuẩ" (từ lạ) được tự sửa thành "của"; ⌫ trả lại "cuẩ"; Space sau đó giữ "cuẩ"
    // thay vì chính sách "Trả phím thô" đổi thành "cuaar".
    let p = typedThenSpace("cuaar")
    XCTAssertNotNil(p.pendingUndo)
    _ = press(p, Self.deleteKey)
    XCTAssertEqual(p.transformed.precomposedStringWithCanonicalMapping, "cuẩ")
    XCTAssertEqual(p.pendingCommitAction()?.action, InputProcessor.CommitAction.none)
  }

  func testOtherKeyCancelsUndo() {
    let p = typedThenSpace("khoongg")
    XCTAssertNotNil(p.pendingUndo)
    _ = press(p, Self.aKey)
    XCTAssertNil(p.pendingUndo)
    _ = press(p, Self.deleteKey)
    XCTAssertEqual(Defaults[.typoCorrectionExceptions], [], "⌫ sau phím khác là xoá thường")
  }

  func testNewWordFromOutsideCancelsUndo() {
    let p = typedThenSpace("khoongg")
    p.newWord()  // click chuột, đổi app
    XCTAssertNil(p.pendingUndo)
  }

  func testNoUndoStateWithoutAutoCorrect() {
    let p = typedThenSpace("tooi")
    XCTAssertNil(p.pendingUndo)
  }

  func testExceptionsCapped() {
    for i in 0..<(InputProcessor.maxTypoCorrectionExceptions + 5) {
      InputProcessor.rememberTypoCorrectionException("x\(i)")
    }
    InputProcessor.rememberTypoCorrectionException("X0")  // đã bị đẩy ra, thêm lại cuối
    let list = Defaults[.typoCorrectionExceptions]
    XCTAssertEqual(list.count, InputProcessor.maxTypoCorrectionExceptions)
    XCTAssertEqual(list.last, "x0")
  }

  // MARK: - Gom công tắc

  func testFoldSuggestionToggleKeepsUserChoice() {
    Defaults[.suggestionEnabled] = false
    Defaults[.autoApplyHighConfidenceSuggestion] = true
    StartupMigrations.foldSuggestionToggle()
    XCTAssertFalse(Defaults[.autoApplyHighConfidenceSuggestion], "đã tắt gợi ý → tắt tự sửa khi xuống từ")
    XCTAssertTrue(Defaults[.suggestionEnabled])

    Defaults[.autoApplyHighConfidenceSuggestion] = true
    StartupMigrations.foldSuggestionToggle()
    XCTAssertTrue(Defaults[.autoApplyHighConfidenceSuggestion], "idempotent: lần sau không đụng")
  }

  func testImportOldBackupWithSuggestionOffFolds() {
    Defaults[.autoApplyHighConfidenceSuggestion] = true
    UserDataMigration.importExport(UserDataExport(suggestionEnabled: false))
    XCTAssertFalse(Defaults[.autoApplyHighConfidenceSuggestion])
    XCTAssertTrue(Defaults[.suggestionEnabled])
  }

  // MARK: - B1: không chờ nạp từ điển trên đường gõ

  func testDictionaryLookupNeverBlocksBeforeLoad() {
    let slow: () -> String = {
      Thread.sleep(forTimeInterval: 0.5)
      return "không\t695\n"
    }
    let d = AutocorrectDictionary(syllableTSV: slow(), phraseText: "")
    let start = Date()
    XCTAssertEqual(d.frequency("không"), 0, "chưa nạp → coi như không có dữ liệu")
    XCTAssertLessThan(Date().timeIntervalSince(start), 0.2, "không chờ phân tích tệp")
    d.warmUp()
    XCTAssertTrue(d.isLoaded)
    XCTAssertEqual(d.frequency("không"), 695)
  }

  // MARK: - B2: tiền kiểm phím lặp

  func testHasRepeatedKey() {
    let telex = KeySpaceCorrector.markKeys(for: .Telex)
    let vni = KeySpaceCorrector.markKeys(for: .VNI)
    XCTAssertTrue(KeySpaceCorrector.hasRepeatedKey(Array("thhanhf"), markKeys: telex))
    XCTAssertTrue(KeySpaceCorrector.hasRepeatedKey(Array("dduwowcjc"), markKeys: telex))
    XCTAssertTrue(KeySpaceCorrector.hasRepeatedKey(Array("khong6g"), markKeys: vni))
    XCTAssertFalse(KeySpaceCorrector.hasRepeatedKey(Array("hello"[...].replacingOccurrences(of: "ll", with: "l")), markKeys: telex))
    XCTAssertFalse(KeySpaceCorrector.hasRepeatedKey(Array("swift"), markKeys: telex))
  }

  // MARK: - B3: gợi ý hoà điểm không được tự áp

  func testTiedSuggestionsAreNotAutoApplied() {
    let tied = ["ma", "mà", "má"].map { SuggestionCandidate(word: $0, score: 1.0) }
    XCTAssertNil(InputProcessor.uniqueConfidentSuggestion(tied))
    let clear = [SuggestionCandidate(word: "việt", score: 1.0), SuggestionCandidate(word: "viết", score: 0.7)]
    XCTAssertEqual(InputProcessor.uniqueConfidentSuggestion(clear)?.word, "việt")
    XCTAssertNil(InputProcessor.uniqueConfidentSuggestion([SuggestionCandidate(word: "x", score: 0.7)]))
  }
}
