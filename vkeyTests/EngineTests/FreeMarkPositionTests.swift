import XCTest
import Defaults
@testable import VKeyCore
@testable import vkey

/// Dấu mũ gõ SAU phụ âm cuối (bộ đo GĐ2, lớp "mũ | sau phụ âm cuối" 90,68%).
///
/// Vần `ênh`, `êch`, `uân`, `uâng`, `uât` chỉ có thật khi đã mang mũ: trước khi vá, trạng
/// thái chưa mũ (`benh`, `khuan`) bị validator coi là recovery ngay, `WordBuffer` khoá phím
/// thô và phím mũ tới sau không còn tác dụng (`benhe` → `benhe`). Móc/trăng không dính
/// vì `ung`, `on`, `an` là vần có thật.
final class FreeMarkPositionTests: SpellResetTestCase {

  override func setUp() {
    super.setUp()
    // Cấu hình mặc định của sản phẩm, như bộ đo và ảnh chụp vàng.
    snapshot = DefaultsSnapshot(
      .autoTypoCorrection, .newStyleTonePlacement, .freeMarkModeEnabled, .allowedZWJF)
    Defaults[.autoTypoCorrection] = true
    Defaults[.newStyleTonePlacement] = true
    Defaults[.freeMarkModeEnabled] = false
    Defaults[.allowedZWJF] = true
  }

  override func tearDown() {
    snapshot?.restore()
    snapshot = nil
    super.tearDown()
  }

  private var snapshot: DefaultsSnapshot?

  private func nfc(_ s: String) -> String { s.precomposedStringWithCanonicalMapping }

  // MARK: - Telex

  func testTelexCircumflexAfterFinalConsonant() {
    let cases: [(String, String)] = [
      ("benhe", "bênh"), ("benhes", "bếnh"), ("benhef", "bềnh"), ("benhej", "bệnh"),
      ("bechej", "bệch"), ("kenhe", "kênh"), ("ghenhef", "ghềnh"), ("ddenhe", "đênh"),
      ("xuana", "xuân"), ("thuanaf", "thuần"), ("tuatas", "tuất"), ("khuanga", "khuâng"),
      ("XUANA", "XUÂN"),
    ]
    for (keys, expected) in cases {
      XCTAssertEqual(nfc(telex(keys)), expected, keys)
    }
  }

  func testTelexCircumflexBetweenFinalConsonantLetters() {
    XCTAssertEqual(nfc(telex("khuanag")), "khuâng")
  }

  func testVNICircumflexAfterFinalConsonant() {
    let cases: [(String, String)] = [
      ("benh6", "bênh"), ("benh61", "bếnh"), ("benh62", "bềnh"), ("benh65", "bệnh"),
      ("bech65", "bệch"), ("d9enh6", "đênh"), ("xuan6", "xuân"), ("thuan62", "thuần"),
      ("khuang6", "khuâng"), ("khuan6g", "khuâng"),
    ]
    for (keys, expected) in cases {
      XCTAssertEqual(nfc(vni(keys)), expected, keys)
    }
  }

  /// Móc / trăng sau phụ âm cuối vốn đã đúng 100% — giữ nguyên.
  func testHornAndBreveAfterFinalConsonantUnchanged() {
    XCTAssertEqual(nfc(telex("tuongw")), "tương")
    XCTAssertEqual(nfc(telex("tuongwf")), "tường")
    XCTAssertEqual(nfc(telex("bangw")), "băng")
    XCTAssertEqual(nfc(vni("tuong7")), "tương")
    XCTAssertEqual(nfc(vni("bang8")), "băng")
  }

  // MARK: - Không lộ dấu khi gõ tiếng Anh / chữ không thành âm tiết

  /// Trạng thái chờ mũ chỉ nhận khi chữ hiện ra trùng phím thô; phím thanh trên vần
  /// chưa mũ, phần dư, hay ranh giới camelCase vẫn trả phím thô như cũ.
  func testUnfinishedRhymeStaysRawKeys() {
    for keys in [
      "tech", "techs", "echo", "bench", "benh", "benhs", "bechj", "Huang", "huangs",
      "Xuan", "tuats", "Duane", "Guatemala", "enhance", "technical", "teCh", "beNh",
    ] {
      XCTAssertEqual(telex(keys), keys, keys)
    }
    for keys in ["benh1", "bech5", "tuan2"] {
      XCTAssertEqual(vni(keys), keys, keys)
    }
  }

  /// ⌫ ngay sau phím mũ đưa về đúng chữ trước đó (gõ tới = phát lại).
  func testBackspaceAfterLateCircumflex() {
    let p = InputProcessor(method: .Telex)
    p.newWord()
    for c in "benhe" { p.push(char: c) }
    XCTAssertEqual(nfc(p.transformed), "bênh")
    _ = p.pop(usesNFC: true)
    XCTAssertEqual(p.transformed, "benh")
    p.push(char: "e")
    XCTAssertEqual(nfc(p.transformed), "bênh")
  }
}
