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
  private func screen(_ keys: String, method: TypingMethods = .Telex) -> (before: String, after: String) {
    let p = InputProcessor(method: method)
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

  // MARK: - Đối chiếu bộ gõ khác (12/2026)

  /// Chữ đang hiện (chưa xuống từ) sau khi gõ `keys`, rồi `backspaces` lần ⌫, rồi `more`.
  private func typed(
    _ keys: String, method: TypingMethods = .Telex, backspaces: Int = 0, then more: String = ""
  ) -> String {
    let p = InputProcessor(method: method)
    p.changeActiveApp("com.apple.TextEdit")
    p.newWord()
    for c in keys { p.push(char: c) }
    for _ in 0..<backspaces { _ = p.pop(usesNFC: true) }
    for c in more { p.push(char: c) }
    return p.transformed
  }

  /// PHTV#57: `đi`, `đo`, `đa` gõ bằng `d` cuối bị coi là tiếng Anh (`did`, `dod`, `dad`).
  func testPeerPHTV57_dFinalInitialToggleIsNotTreatedAsEnglish() {
    Defaults[.spellCheckEnabled] = true
    for (keys, want) in [("did", "đi"), ("dod", "đo"), ("dad", "đa"), ("ddi", "đi")] {
      XCTAssertEqual(screen(keys).after, want, keys)
    }
  }

  /// PHTV#90 (`feature` → "fefetureeủe"), PHTV#165 (`Engineer` → "Enginẻer"),
  /// XKey#60 (`haproxy` → "hảpoxy"), XKey#92 (`startup` → "stả…"), XKey#98 (`winner` → "winnẻ",
  /// `microsoft` → "micrồt"), GoNhanh#26 (`text` → "tẽt", `where` → "ửhee"): từ Anh phải còn
  /// nguyên sau dấu cách khi bật kiểm chính tả.
  func testPeerEnglishWordsKeepScreenAfterSpace() {
    Defaults[.spellCheckEnabled] = true
    for w in ["feature", "Engineer", "engineer", "haproxy", "startup", "winner", "microsoft", "text", "where"] {
      XCTAssertEqual(screen(w).after, w, w)
    }
  }

  /// PHTV#90 báo lỗi khi TẮT kiểm chính tả: vkey không chèn chữ thừa như "fefetureeủe",
  /// số chữ trên màn hình bằng số phím đã gõ.
  func testPeerEnglishWordsWithSpellCheckOffKeepLength() {
    Defaults[.spellCheckEnabled] = false
    for w in ["feature", "Engineer", "winner", "text"] {
      let r = screen(w)
      XCTAssertFalse(r.after.contains("ủe"), "\(w) -> \(r.after)")
      XCTAssertEqual(r.after.count, w.count, "\(w) -> \(r.after): không được thêm/bớt chữ")
    }
  }

  /// XKey#92: `runs` là âm tiết Việt hợp lệ ("rún"), tiếng Việt được ưu tiên hơn động từ Anh.
  func testPeerXKey92_runsStaysVietnamese() {
    Defaults[.spellCheckEnabled] = true
    XCTAssertEqual(screen("runs").after, "rún")
  }

  /// XKey#149: `hw`, `lw` không thành `hư`, `lư`. vkey: `allowedZWJF` bật (mặc định) giữ `w` thô
  /// cho từ vay (web, word), tắt thì `w` là phím móc Telex cổ điển (CHANGELOG 2.13 "w là ư").
  /// Lựa chọn thiết kế; XKey tự sinh `ư` ngay.
  /// GoNhanh docs/core-engine-algorithm.md: `nhw` → `như`, `kw` giữ nguyên.
  func testPeerXKey149_hwAndLwDependOnZWJFSwitch() {
    withZWJF(true) {
      XCTAssertEqual(typed("hw"), "hw")
      XCTAssertEqual(typed("lw"), "lw")
      XCTAssertEqual(typed("kw"), "kw")
    }
    withZWJF(false) {
      XCTAssertEqual(typed("hw"), "hư")
      XCTAssertEqual(typed("lw"), "lư")
      XCTAssertEqual(typed("nhw"), "như")
      XCTAssertEqual(typed("kw"), "kw", "GoNhanh doc: `kw` giữ nguyên (k không đứng trước ư)")
    }
  }

  /// GoNhanh docs/core-engine-algorithm.md: `w` sau `uo`/`ua` — `mua`+`w` → `mưa`,
  /// `truong`+`w` → `trương`, `nguoi`+`w` → `ngươi`, `duoc`+`w` → `dươc` (lúc đang gõ).
  func testPeerGoNhanhHornOnUoCluster() {
    XCTAssertEqual(typed("muaw"), "mưa")  // chỉ `ua`: móc ở `u`
    XCTAssertEqual(typed("truongw"), "trương")
    XCTAssertEqual(typed("nguoiw"), "ngươi")
    XCTAssertEqual(typed("duocw"), "dươc")
    Defaults[.spellCheckEnabled] = true
    // "dươc" không phải âm tiết: xuống từ thì trả phím thô (GoNhanh giữ "dươc" trên màn hình).
    XCTAssertEqual(screen("duocw").after, "duocw")
    XCTAssertEqual(screen("dduowcj").after, "được")
  }

  /// GoNhanh docs/core-engine-algorithm.md: hoàn tác bằng phím lặp (khi đang gõ).
  /// `aa`→`â`→`aa`, `as`→`á`→`as`, `dd`→`đ`→`dd`, `ww`→`ư`→`w`: vkey ra `ww` (không ra một `w`,
  /// giới hạn đã ghi ở `ZWJFOffTelexTests.testDoubleWCancelsWithoutGhostU_whenZWJFOff`).
  func testPeerGoNhanhUndoByRepeatedKey() {
    XCTAssertEqual(typed("aa"), "â")
    XCTAssertEqual(typed("aaa"), "aa")
    XCTAssertEqual(typed("as"), "á")
    XCTAssertEqual(typed("ass"), "as")
    XCTAssertEqual(typed("dd"), "đ")
    XCTAssertEqual(typed("ddd"), "dd")
    withZWJF(false) {
      XCTAssertEqual(typed("w"), "ư")
      XCTAssertEqual(typed("ww"), "ww")
    }
  }

  /// GoNhanh docs/core-engine-algorithm.md: `Claus` giữ `s` vì `cl` không phải phụ âm đầu tiếng Việt.
  func testPeerGoNhanhClausKeepsS() {
    XCTAssertEqual(typed("Claus"), "Claus")
    XCTAssertEqual(typed("claus"), "claus")
    Defaults[.spellCheckEnabled] = true
    XCTAssertEqual(screen("Claus").after, "Claus")
  }

  /// PHTV#98 / GoNhanh#211 ("kéo dài nguyên âm"): `a`+`s`+`aa` → "áaa", `nhe`+`s`+`ee` → "nhéee".
  /// vkey KHÔNG hỗ trợ kéo dài: âm tiết không hợp lệ thì hiện đúng phím đã gõ. Điều cần giữ là
  /// dấu không nhảy sang nguyên âm giữa ("aáa", "nheée" là kết quả sai của PHTV trước khi sửa).
  /// OpenKey#344 mục 2 (`dduf`+`uu`, `mayf`+`y`, `gif`+`ii`) cùng nhóm.
  func testPeerVowelElongationShowsRawKeysNotMisplacedTone() {
    for keys in ["asaa", "asaaa", "nhesee", "haraa", "ddufuu", "mayfy", "gifii"] {
      XCTAssertEqual(typed(keys), keys, "\(keys): vkey không kéo dài nguyên âm, hiện phím thô")
    }
  }

  /// bamboo-core: dấu dời khi âm tiết đổi. `chuyr` → "chuỷ", gõ tiếp `een` → "chuyển".
  func testPeerBambooToneMovesWhenSyllableGrows() {
    XCTAssertEqual(typed("chuyr"), "chuỷ")
    XCTAssertEqual(typed("chuyreen"), "chuyển")
    XCTAssertEqual(typed("chuyeenr"), "chuyển")
    Defaults[.spellCheckEnabled] = true
    XCTAssertEqual(screen("chuyreen").after, "chuyển")
  }

  /// OpenKey#344 mục 1: ⌫ rồi gõ tiếp, phím đã xoá không được hiện lại khi trả phím thô.
  /// OpenKey kỳ vọng "chajk" (theo ký tự trên màn hình). vkey: ⌫ = huỷ MỘT PHÍM (phát lại các
  /// phím còn lại, `WordBuffer.pop`), nên "chứ" → "chư" rồi `ajk` → "chuwajk": đúng với chuỗi phím
  /// còn lại, khác kỳ vọng của OpenKey. Lựa chọn thiết kế.
  func testPeerOpenKey344BackspaceUndoesOneKey() {
    XCTAssertEqual(typed("chuws", backspaces: 1), "chư")
    XCTAssertEqual(typed("chuws", backspaces: 1, then: "ajk"), "chuwajk")
    XCTAssertEqual(typed("dduwowcj", backspaces: 2, then: "k"), "đươk")
    Defaults[.spellCheckEnabled] = true
    // Xuống từ: trả đúng các phím còn lại "dduwow" + "k", không thêm lại "cj".
    let p = InputProcessor(method: .Telex)
    p.changeActiveApp("com.apple.TextEdit")
    p.newWord()
    for c in "dduwowcj" { p.push(char: c) }
    _ = p.pop(usesNFC: true)
    _ = p.pop(usesNFC: true)
    p.push(char: "k")
    _ = EventSimulator.drainRecordedOutputForTests()
    XCTAssertTrue(p.applySpellDecisionAndAdvance(endingChar: " ", swallowEndingChar: true))
    let outs = EventSimulator.drainRecordedOutputForTests().map { "\($0)" }.joined()
    XCTAssertTrue(outs.contains("dduwowk"), outs)
    XCTAssertFalse(outs.contains("cj"), outs)
  }

  /// OpenKey#344 mục 3 (VNI): chữ số sau chữ không bị nuốt rồi nhảy ký tự.
  /// `o87`, `a76`, `a71` hiện đúng phím đã gõ (khớp kỳ vọng OpenKey). `d9ot87`, `a8n76`, `pho6i87`:
  /// OpenKey kỳ vọng giữ phần đã biến đổi ("đot87", "ăn76"); vkey trả CẢ từ về phím thô khi
  /// dấu cuối không hợp lệ. Lựa chọn thiết kế (từ không hợp lệ = phím thô).
  func testPeerOpenKey344VniDigitNotSwallowed() {
    XCTAssertEqual(typed("o87", method: .VNI), "o87")
    XCTAssertEqual(typed("a76", method: .VNI), "a76")
    XCTAssertEqual(typed("a71", method: .VNI), "a71")
    for keys in ["d9ot87", "a8n76", "pho6i87"] {
      XCTAssertEqual(typed(keys, method: .VNI), keys, "\(keys): trả phím thô, không nuốt/nhảy chữ")
    }
  }
}
