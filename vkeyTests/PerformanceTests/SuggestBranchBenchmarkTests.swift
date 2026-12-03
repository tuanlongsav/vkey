import Defaults
import XCTest

@testable import VKeyCore
@testable import vkey

/// 6.0 GĐ2.2 — chi phí nhánh `.suggest` của `SpellDecisionEngine` (xuống từ hỏng cần
/// recovery, chữ không phải từ tiếng Việt / tiếng Anh). Trước GĐ2 nhánh này chạy
/// Levenshtein trên cả từ điển (~9k từ) ở mỗi lần xuống từ hỏng dù kết quả chỉ dùng để tự
/// áp khi có đúng một từ khớp.
final class SuggestBranchBenchmarkTests: SpellResetTestCase {
  static let inputs = ["thih", "khongg", "nguoiw", "tramff", "bnam", "cuarr", "hjeu", "truongz", "duoc", "nguoi"]

  func test_benchmark_suggestBranch() {
    let engine = SpellDecisionEngine.shared
    _ = engine.evaluate(rawInput: "thih", transformed: "thih", needsRecovery: true)
    measure {
      for _ in 0..<20 {
        for word in Self.inputs {
          _ = engine.evaluate(rawInput: word, transformed: word, needsRecovery: true)
        }
      }
    }
  }
}
