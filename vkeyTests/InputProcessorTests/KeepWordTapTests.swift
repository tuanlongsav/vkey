import AppKit
import Defaults
import XCTest

@testable import VKeyCore
@testable import vkey

/// 6.0 GĐ3.2: chạm-thả một phím bổ trợ giữa từ → giữ nguyên từ đang gõ.
final class KeepWordTapTests: SpellResetTestCase {
  private let control = UInt64(NSEvent.ModifierFlags.control.rawValue)
  private let option = UInt64(NSEvent.ModifierFlags.option.rawValue)
  private let shift = UInt64(NSEvent.ModifierFlags.shift.rawValue)
  private var snapshot: DefaultsSnapshot?

  override func setUp() {
    super.setUp()
    snapshot = DefaultsSnapshot(
      .keepWordModifier, .typoCorrectionExceptions, .statisticsEnabled, .macros, .macroEnabled)
    Defaults[.typoCorrectionExceptions] = []
    Defaults[.statisticsEnabled] = false
  }

  override func tearDown() {
    snapshot?.restore()
    super.tearDown()
  }

  func testDefaultIsOff() {
    Defaults.reset(.keepWordModifier)
    XCTAssertEqual(Defaults[.keepWordModifier], 0)
  }

  // MARK: - Máy trạng thái chạm-thả

  private func flags(_ hook: EventHook, _ mods: UInt64, keep: UInt64, toggle: UInt64) -> Bool {
    hook.handleKeepWordTap(type: .flagsChanged, currentMods: mods, keepTarget: keep, toggleTarget: toggle)
  }

  func testCleanTapFires() {
    let hook = EventHook(inputProcessor: InputProcessor(method: .Telex))
    let toggle = shift | option
    XCTAssertFalse(flags(hook, control, keep: control, toggle: toggle))
    XCTAssertTrue(flags(hook, 0, keep: control, toggle: toggle))
    XCTAssertFalse(flags(hook, option, keep: option, toggle: toggle))
    XCTAssertTrue(flags(hook, 0, keep: option, toggle: toggle))
  }

  /// ⇧⌥ (phím tắt chuyển Việt/Anh mặc định) thả ⇧ trước: còn đúng ⌥ nhưng không phải chạm ⌥.
  func testShiftOptionHotkeyIsNotATap() {
    let hook = EventHook(inputProcessor: InputProcessor(method: .Telex))
    let toggle = shift | option
    // ⇧ xuống, ⌥ xuống, ⇧ lên, ⌥ lên
    XCTAssertFalse(flags(hook, shift, keep: option, toggle: toggle))
    XCTAssertFalse(flags(hook, shift | option, keep: option, toggle: toggle))
    XCTAssertFalse(flags(hook, option, keep: option, toggle: toggle))
    XCTAssertFalse(flags(hook, 0, keep: option, toggle: toggle))
    // ⌥ xuống, ⇧ xuống, … (modifier lạ) → huỷ
    XCTAssertFalse(flags(hook, option, keep: option, toggle: toggle))
    XCTAssertFalse(flags(hook, shift | option, keep: option, toggle: toggle))
    XCTAssertFalse(flags(hook, shift, keep: option, toggle: toggle))
    XCTAssertFalse(flags(hook, 0, keep: option, toggle: toggle))
  }

  /// Giữ phím bổ trợ + phím chữ (⌃A, ⌥E) là tổ hợp, không phải chạm.
  func testComboWithLetterIsNotATap() {
    let hook = EventHook(inputProcessor: InputProcessor(method: .Telex))
    XCTAssertFalse(flags(hook, control, keep: control, toggle: shift | option))
    XCTAssertFalse(hook.handleKeepWordTap(
      type: .keyDown, currentMods: control, keepTarget: control, toggleTarget: shift | option))
    XCTAssertFalse(flags(hook, 0, keep: control, toggle: shift | option))
  }

  /// Trùng phím tắt chuyển Việt/Anh (người dùng đặt phím tắt là ⌥ đơn) → nhường phím tắt.
  func testSameAsToggleHotkeyNeverFires() {
    let hook = EventHook(inputProcessor: InputProcessor(method: .Telex))
    XCTAssertFalse(flags(hook, option, keep: option, toggle: option))
    XCTAssertFalse(flags(hook, 0, keep: option, toggle: option))
  }

  func testDisablingKeepWordCancelsAnArmedTap() {
    let hook = EventHook(inputProcessor: InputProcessor(method: .Telex))
    let toggle = shift | option
    XCTAssertFalse(flags(hook, control, keep: control, toggle: toggle))
    XCTAssertFalse(flags(hook, 0, keep: 0, toggle: toggle))
    // Caps Lock cũng gửi flagsChanged nhưng nằm ngoài tập modifier được theo dõi.
    XCTAssertFalse(flags(hook, 0, keep: control, toggle: toggle))
    XCTAssertFalse(flags(hook, control, keep: control, toggle: toggle))
    XCTAssertTrue(flags(hook, 0, keep: control, toggle: toggle))
  }

  func testTapRecoveryCancelsAnArmedTap() {
    let hook = EventHook(inputProcessor: InputProcessor(method: .Telex))
    let toggle = shift | option
    XCTAssertFalse(flags(hook, control, keep: control, toggle: toggle))
    hook.resyncAfterTapGap()
    XCTAssertFalse(flags(hook, 0, keep: control, toggle: toggle))
  }

  // MARK: - Bộ xử lý

  private func typed(_ keys: String) -> InputProcessor {
    let p = InputProcessor(method: .Telex)
    p.newWord()
    for c in keys { p.push(char: c) }
    return p
  }

  func testKeepSkipsAutoCorrectAndSpellCheck() {
    let p = typed("khoongg")
    XCTAssertNotNil(p.pendingCommitAction(), "đối chứng: không chạm thì có tự sửa")
    p.keepCurrentWordAsTyped()
    XCTAssertTrue(p.wordBuffer.keepsAsTyped)
    XCTAssertNil(p.pendingCommitAction())
  }

  func testKeepSkipsMacro() {
    Defaults[.macroEnabled] = true
    Defaults[.macros] = [Macro(from: "dc", to: "địa chỉ")]
    let p = typed("dc")
    p.keepCurrentWordAsTyped()
    XCTAssertFalse(p.expandMacroAndAdvance(endingChar: " "))
    XCTAssertEqual(p.transformed, "dc")
  }

  func testKeepLastsOnlyForCurrentWord() {
    let p = InputProcessor(method: .Telex)
    p.newWord()
    p.keepCurrentWordAsTyped()
    XCTAssertFalse(p.wordBuffer.keepsAsTyped, "từ rỗng: chạm không có tác dụng")

    for c in "khoongg" { p.push(char: c) }
    p.keepCurrentWordAsTyped()
    _ = p.pop(usesNFC: true)
    XCTAssertTrue(p.wordBuffer.keepsAsTyped, "⌫ trong từ vẫn giữ")
    p.newWord()
    XCTAssertFalse(p.wordBuffer.keepsAsTyped, "từ mới thì xoá")
    for c in "khoongg" { p.push(char: c) }
    XCTAssertNotNil(p.pendingCommitAction())
  }

  func testDeletingWholeWordClearsKeep() {
    let p = typed("ab")
    p.keepCurrentWordAsTyped()
    _ = p.pop(usesNFC: true)
    _ = p.pop(usesNFC: true)
    XCTAssertTrue(p.keys.isEmpty)
    XCTAssertFalse(p.wordBuffer.keepsAsTyped)
  }

  /// Esc vẫn là trả phím thô.
  func testEscapeStillRestoresRaw() {
    _ = EventSimulator.drainRecordedOutputForTests()
    let p = typed("vieetj")
    p.keepCurrentWordAsTyped()
    let esc = CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: true)!
    esc.flags = []
    XCTAssertNil(p.handleEvent(event: esc))
    let output = EventSimulator.drainRecordedOutputForTests()
    let typed = output.compactMap { entry -> String? in
      if case .replacement(_, let text, _, _) = entry { return text }
      return nil
    }.joined()
    XCTAssertTrue(typed.hasSuffix("eetj"), "trả phím thô: \(output)")
  }
}
