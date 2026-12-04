import AppKit
import Defaults
import XCTest

@testable import VKeyCore
@testable import vkey

/// Lỗi các bộ gõ cùng loại (XKey, PHTV) sửa trong tháng 11–12/2026, thử lại trên vkey.
final class PeerRegressionTests: SpellResetTestCase {
  private var snapshot: DefaultsSnapshot?

  override func setUp() {
    super.setUp()
    snapshot = DefaultsSnapshot(
      .statisticsEnabled, .macroEnabled, .macros, .autoCapitalizeEnabled, .typoCorrectionExceptions,
      .autoTypoCorrection, .unknownSyllablePolicy)
    Defaults[.statisticsEnabled] = false
    Defaults[.typoCorrectionExceptions] = []
    _ = EventSimulator.drainRecordedOutputForTests()
  }

  override func tearDown() {
    _ = EventSimulator.drainRecordedOutputForTests()
    snapshot?.restore()
    super.tearDown()
  }

  /// Chữ trên màn hình sau khi gõ `keys` rồi dấu cách: chữ đang hiện, áp các lần phát ở phím kết từ.
  private func screen(_ keys: String) -> (before: String, after: String) {
    let p = InputProcessor(method: .Telex)
    p.changeActiveApp("com.apple.TextEdit")
    p.newWord()
    for c in keys { p.push(char: c) }
    let before = p.transformed
    _ = EventSimulator.drainRecordedOutputForTests()
    let advanced = p.applySpellDecisionAndAdvance(endingChar: " ", swallowEndingChar: true)
    var text = before
    for out in EventSimulator.drainRecordedOutputForTests() {
      switch out {
      case .optionBackspace: text = ""
      case .backspace(let n): text = String(text.dropLast(n))
      case .string(let s): text += s
      case .replacement(let bs, let s, _, _): text = String(text.dropLast(bs)) + s
      }
    }
    if !advanced { text += " " }
    return (before, text.trimmingCharacters(in: .whitespaces))
  }

  // MARK: - Từ tiếng Anh có phím dấu Telex gõ đúp

  /// Trước bản sửa, 275 từ Anh thông dụng có `ss/ff/rr/xx/jj` bị giữ sai khi bật kiểm chính tả.
  /// `traffic` hiện "trafic" (ff huỷ huyền), `address` hiện "ađress": xuống từ trả lại từ Anh.
  func testEnglishWordWithDoubledToneKeyIsRestored() {
    Defaults[.spellCheckEnabled] = true
    for word in ["traffic", "address", "current", "warrant", "coffee", "necessary", "different", "issue"] {
      XCTAssertEqual(screen(word).after, word, word)
    }
    XCTAssertEqual(screen("wirreguard").after, "wireguard", "wirreguard không phải từ Anh: giữ màn hình")
  }

  /// Phím đúp để huỷ dấu mà chữ còn lại là từ thật: giữ chữ trên màn hình.
  func testDoubledToneKeyStillCancelsWhenScreenIsAWord() {
    Defaults[.spellCheckEnabled] = true
    XCTAssertEqual(screen("ass").after, "as")
    XCTAssertEqual(screen("vieetjj").after, "việt")
  }

  func testSpellCheckOffKeepsScreen() {
    Defaults[.spellCheckEnabled] = false
    XCTAssertEqual(screen("traffic").after, "trafic")
    XCTAssertEqual(screen("address").after, "ađress")
  }

  // MARK: - Khoá macro có phím dấu Telex

  func testMacroTriggerMatchesRawKeysWhenScreenDiffers() {
    let macros = [Macro(from: "omw", to: "on my way"), Macro(from: "ddc", to: "được")]
    XCTAssertEqual(
      MacroExpander.macroTarget(for: "ơm", rawKeys: "omw", endingChar: " ", macros: macros),
      "on my way ")
    XCTAssertEqual(
      MacroExpander.macroTarget(for: "đc", rawKeys: "ddc", endingChar: " ", macros: macros),
      "được ")
    // Tự viết hoa đầu câu: màn hình "Ơm", phím thô ghi "omw".
    XCTAssertEqual(
      MacroExpander.macroTarget(for: "Ơm", rawKeys: "omw", endingChar: " ", macros: macros),
      "On my way ")
    XCTAssertNil(MacroExpander.macroTarget(for: "ơm", rawKeys: "om", endingChar: " ", macros: macros))
  }

  func testMacroScreenMatchWinsOverRawKeys() {
    let macros = [Macro(from: "đc", to: "địa chỉ"), Macro(from: "ddc", to: "được")]
    XCTAssertEqual(
      MacroExpander.macroTarget(for: "đc", rawKeys: "ddc", endingChar: " ", macros: macros),
      "địa chỉ ")
  }

  func testTypedMacroWithTelexMarkKeyExpands() {
    Defaults[.macroEnabled] = true
    Defaults[.macros] = [Macro(from: "omw", to: "on my way")]
    let p = InputProcessor(method: .Telex)
    p.changeActiveApp("com.apple.TextEdit")
    p.newWord()
    for c in "omw" { p.push(char: c) }
    XCTAssertEqual(p.transformed, "ơm")
    XCTAssertTrue(p.expandMacroAndAdvance(endingChar: " "))
  }

  // MARK: - Phím tắt chỉ-modifier: giữ lâu hoặc bấm chuột giữa thì không bắn

  private let shiftOption =
    UInt64(NSEvent.ModifierFlags.shift.rawValue) | UInt64(NSEvent.ModifierFlags.option.rawValue)

  func testModifierHotkeyFiresOnQuickTap() {
    var t = ModifierHotkeyTracker()
    XCTAssertFalse(t.handle(type: .flagsChanged, currentMods: shiftOption, modifierTarget: shiftOption, now: 10))
    XCTAssertTrue(t.handle(type: .flagsChanged, currentMods: 0, modifierTarget: shiftOption, now: 10.3))
  }

  func testModifierHotkeyIgnoresLongHold() {
    var t = ModifierHotkeyTracker()
    XCTAssertFalse(t.handle(type: .flagsChanged, currentMods: shiftOption, modifierTarget: shiftOption, now: 10))
    XCTAssertFalse(t.handle(type: .flagsChanged, currentMods: 0, modifierTarget: shiftOption, now: 11))
  }

  func testModifierHotkeyCancelledByMiddleClick() {
    var t = ModifierHotkeyTracker()
    XCTAssertFalse(t.handle(type: .flagsChanged, currentMods: shiftOption, modifierTarget: shiftOption, now: 10))
    XCTAssertFalse(t.handle(type: .otherMouseDown, currentMods: shiftOption, modifierTarget: shiftOption, now: 10.1))
    XCTAssertFalse(t.handle(type: .flagsChanged, currentMods: 0, modifierTarget: shiftOption, now: 10.2))
  }
}
