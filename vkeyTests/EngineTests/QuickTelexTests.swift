import Defaults
import XCTest

@testable import VKeyCore
@testable import vkey

/// 6.0 GĐ3.1: gõ tắt kiểu UniKey cho Telex (hai công tắc, mặc định tắt).
final class QuickTelexTests: SpellResetTestCase {
  private var snapshot: DefaultsSnapshot?

  override func setUp() {
    super.setUp()
    snapshot = DefaultsSnapshot(.quickInitialDoubles, .quickConsonants, .allowedZWJF)
    Defaults.reset(.quickInitialDoubles)
    Defaults.reset(.quickConsonants)
    Defaults.reset(.allowedZWJF)
  }

  override func tearDown() {
    snapshot?.restore()
    super.tearDown()
  }

  private func on(doubles: Bool = false, consonants: Bool = false) {
    Defaults[.quickInitialDoubles] = doubles
    Defaults[.quickConsonants] = consonants
  }

  private func nfc(_ s: String) -> String { s.precomposedStringWithCanonicalMapping }

  func testDefaultsAreOff() {
    XCTAssertFalse(Defaults[.quickInitialDoubles])
    XCTAssertFalse(Defaults[.quickConsonants])
    XCTAssertFalse(EngineOptions.default.hasQuickTyping)
    // Tắt: hành vi cũ — cặp phụ âm đúp là cụm bất khả, trả phím thô.
    XCTAssertEqual(telex("cca"), "cca")
    XCTAssertEqual(telex("fai"), "fai")
    XCTAssertEqual(telex("cag"), "cag")
  }

  func testInitialDoubles() {
    on(doubles: true)
    let cases: [(String, String)] = [
      ("ccaf", "chà"), ("ggaf", "già"), ("kkoong", "không"), ("nnuwowif", "người"),
      ("qqaf", "quà"), ("ppos", "phó"), ("ttooi", "thôi"), ("cc", "ch"),
      ("Ccaf", "Chà"), ("CCAF", "CHÀ"),
    ]
    for (keys, expected) in cases {
      XCTAssertEqual(nfc(telex(keys)), expected, keys)
    }
    // Chỉ ở đầu từ; giữa từ không đổi.
    XCTAssertEqual(nfc(telex("acc")), "acc")
    // Không đổi phụ âm khác / VNI.
    XCTAssertEqual(telex("bba"), "bba")
    XCTAssertEqual(nfc(vni("cca")), "cca")
    // Công tắc kia không bật theo.
    XCTAssertEqual(telex("fai"), "fai")
  }

  func testQuickInitials() {
    on(consonants: true)
    let cases: [(String, String)] = [
      ("fai", "phai"), ("jaf", "già"), ("jf", "gì"), ("wa", "qua"), ("wyeenf", "quyền"),
      ("Fai", "Phai"), ("FAI", "PHAI"), ("woocs", "quốc"),
    ]
    for (keys, expected) in cases {
      XCTAssertEqual(nfc(telex(keys)), expected, keys)
    }
    // Phím đứng một mình không đổi (chưa có nguyên âm theo sau).
    XCTAssertEqual(telex("f"), "f")
    XCTAssertEqual(telex("j"), "j")
    // Công tắc đúp không bật theo.
    XCTAssertEqual(telex("cca"), "cca")
  }

  func testQuickFinals() {
    on(consonants: true)
    let cases: [(String, String)] = [
      ("cag", "cang"), ("cagf", "càng"), ("tih", "tinh"), ("tihf", "tình"), ("bak", "bach"),
      ("caks", "cách"), ("casg", "cáng"), ("CAG", "CANG"),
    ]
    for (keys, expected) in cases {
      XCTAssertEqual(nfc(telex(keys)), expected, keys)
    }
    // Đã có phụ âm cuối: g/h/k gõ tiếp là chữ thường.
    XCTAssertEqual(nfc(telex("cang")), "cang")
    XCTAssertEqual(nfc(telex("tinh")), "tinh")
    XCTAssertEqual(nfc(telex("cach")), "cach")
  }

  /// Phím thô giữ nguyên: khôi phục tiếng Anh / trả phím thô ra đúng phím đã gõ.
  func testRawRestoreUsesTypedKeys() {
    on(doubles: true, consonants: true)
    XCTAssertEqual(telex("file"), "file")
    XCTAssertEqual(telex("web"), "web")
    XCTAssertEqual(telex("ccc"), "ccc")
    XCTAssertEqual(telex("ccca"), "ccca")
    XCTAssertEqual(telex("fl"), "fl")
    let p = InputProcessor(method: .Telex)
    p.newWord()
    for c in "cag" { p.push(char: c) }
    XCTAssertEqual(String(p.keys), "cag", "keys vẫn là phím thô")
    // ⌫ phát lại từ phím thô.
    _ = p.pop(usesNFC: true)
    XCTAssertEqual(p.transformed, "ca")
  }

  /// w→ư (công tắc z/w/j/f tắt) thắng w→qu; f/j đầu từ vẫn đổi.
  func testZWJFOffKeepsWAsHorn() {
    on(doubles: true, consonants: true)
    withZWJF(false) {
      XCTAssertEqual(nfc(telex("w")), "ư")
      XCTAssertEqual(nfc(telex("wa")), "ưa")
      XCTAssertEqual(nfc(telex("tw")), "tư")
      XCTAssertEqual(nfc(telex("fai")), "phai")
      XCTAssertEqual(nfc(telex("jf")), "gì")
      XCTAssertEqual(telex("z"), "z")
    }
  }

  /// Xuống từ: chữ gõ tắt đúng là từ tiếng Việt thì giữ, không bị trả phím thô / tự sửa.
  func testCommitKeepsQuickTypedWords() {
    on(doubles: true, consonants: true)
    for keys in ["ccaf", "kkoong", "nnaf", "ttooi", "fai", "jf", "woocs", "cagf", "tihf", "caks"] {
      let p = InputProcessor(method: .Telex)
      p.newWord()
      for c in keys { p.push(char: c) }
      let action = p.pendingCommitAction()?.action ?? CommitAction.none
      XCTAssertEqual(action, CommitAction.none, "\(keys) → \(p.transformed)")
    }
  }

  func testVNIUnaffected() {
    on(doubles: true, consonants: true)
    XCTAssertEqual(nfc(vni("ca")), "ca")
    XCTAssertEqual(nfc(vni("cag")), "cag")
    XCTAssertEqual(nfc(vni("fai")), "fai")
  }
}
