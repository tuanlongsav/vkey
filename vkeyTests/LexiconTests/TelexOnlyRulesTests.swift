import Defaults
import XCTest

@testable import VKeyCore
@testable import vkey

/// 6.0 GĐ2.1 — luật riêng của Telex (`Telex.doubledToneSuffixes`, `isTelexCancelResidue`,
/// `isLikelyTelexCancellation`) đọc phím thô theo nghĩa Telex (`ss` = huỷ dấu sắc, `aaa` =
/// huỷ mũ). Phím thô VNI không mang nghĩa đó: VNI `trroi72` ra "trời" (engine bỏ `r` lặp)
/// trước đây rơi vào nhánh "dấu lặp" → `.keepRaw` → thống kê đếm "trroi72" là từ tiếng Anh
/// và tính app đang gõ tiếng Anh.
final class TelexOnlyRulesTests: SpellResetTestCase {
  private let engine = SpellDecisionEngine.shared

  private func config(_ method: TypingMethods) -> SpellDecisionConfig {
    SpellDecisionConfig(typingMethod: method)
  }

  // MARK: - Engine (cấu hình mang kiểu gõ)

  func testDoubledToneRuleSkipsVNI() {
    // Chữ đã là từ tiếng Việt thật → giữ tiếng Việt, không "giữ phím thô".
    XCTAssertEqual(
      engine.evaluate(rawInput: "trroi72", transformed: "trời", needsRecovery: false, config: config(.VNI)),
      .keepVietnamese)
    XCTAssertEqual(
      engine.evaluate(rawInput: "trro73", transformed: "trở", needsRecovery: false, config: config(.VNI)),
      .keepVietnamese)
    XCTAssertEqual(
      engine.evaluate(rawInput: "trra1m", transformed: "trám", needsRecovery: false, config: config(.VNI)),
      .keepVietnamese)
    XCTAssertEqual(
      engine.evaluate(rawInput: "sso61ng", transformed: "sống", needsRecovery: false, config: config(.VNI)),
      .keepVietnamese)
  }

  func testDoubledToneRuleStillAppliesToTelex() {
    XCTAssertEqual(
      engine.evaluate(rawInput: "barr", transformed: "barr", needsRecovery: true, config: config(.Telex)),
      .keepRaw)
    XCTAssertEqual(
      engine.evaluate(rawInput: "class", transformed: "class", needsRecovery: true, config: config(.Telex)),
      .keepRaw)
    XCTAssertEqual(
      engine.evaluate(rawInput: "sso61ng", transformed: "sống", needsRecovery: false, config: config(.Telex)),
      .keepRaw)
  }

  func testCancelResidueRuleSkipsVNI() {
    // `khooong` → "khoong": Telex = gõ thừa phím huỷ mũ (giữ phím thô); VNI không có
    // phím huỷ là chữ cái nên không được hiểu như vậy.
    XCTAssertEqual(
      engine.evaluate(rawInput: "khooong", transformed: "khoong", needsRecovery: false, config: config(.Telex)),
      .keepRaw)
    XCTAssertNotEqual(
      engine.evaluate(rawInput: "khooong", transformed: "khoong", needsRecovery: false, config: config(.VNI)),
      .keepRaw)
  }

  func testTripleVowelCancellationRuleSkipsVNI() {
    // Nhánh `isLikelyTelexCancellation` riêng (chữ không phải Latin trơn nên nhánh phần dư
    // huỷ dấu không bắt): `zooo1` → "zoo1". Telex: 3 nguyên âm gập thành 2 → giữ phím thô.
    XCTAssertEqual(
      engine.evaluate(rawInput: "zooo1", transformed: "zoo1", needsRecovery: false, config: config(.Telex)),
      .keepRaw)
    XCTAssertEqual(
      engine.evaluate(rawInput: "zooo1", transformed: "zoo1", needsRecovery: false, config: config(.VNI)),
      .keepVietnamese)
  }

  // MARK: - Đường gõ thật (`CommitPolicy` lấy kiểu gõ của bộ xử lý)

  private func evaluation(_ keys: String, _ method: TypingMethods) -> CommitPolicy.Evaluation? {
    let p = InputProcessor(method: method)
    p.newWord(keepContext: true)
    for c in keys { p.push(char: c) }
    return p.pendingCommitAction()
  }

  func testVNIProcessorKeepsVietnameseForRealWordsAndCorrectsRepeatedR() {
    let snapshot = DefaultsSnapshot(.statisticsEnabled, .typingMethod)
    defer { snapshot.restore() }
    Defaults[.statisticsEnabled] = false
    // Kiểu gõ đã lưu khác bộ xử lý: bộ xử lý thắng.
    Defaults[.typingMethod] = .Telex
    // Từ VNI thật chứa nguyên âm lặp `oo` không bị đọc nhầm theo luật Telex:
    for (keys, word) in [("coong3", "coỏng"), ("loong1", "loóng"), ("choong5", "choọng")] {
      let e = evaluation(keys, .VNI)
      XCTAssertEqual(e?.decision, .keepVietnamese, "\(keys) → \(word)")
      XCTAssertEqual(e?.action, CommitAction.none, keys)
    }
    // Từ VNI gõ lặp phụ âm `r` không còn bị nhầm phím thanh hỏi Telex lúc đang gõ,
    // và ở lúc xuống từ được bộ tự sửa sửa đúng thay vì bị luật `rr` Telex ép `.keepRaw`:
    for (keys, word) in [("trroi72", "trời"), ("trro73", "trở"), ("trra2", "trà")] {
      let e = evaluation(keys, .VNI)
      XCTAssertEqual(e?.decision, .correctTypo(word), "\(keys) → \(word)")
      XCTAssertEqual(e?.action, .replace(word), keys)
    }
  }
}
