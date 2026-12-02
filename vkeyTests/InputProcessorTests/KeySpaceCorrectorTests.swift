import XCTest

@testable import VKeyCore
@testable import vkey

final class KeySpaceCorrectorTests: XCTestCase {
  private let env = TypingEnvironment(
    options: .default,
    isInstantRestoreEnglish: { _ in false },
    isVietnameseWord: { _ in false }
  )

  private func run(_ keys: String, _ method: TypingMethods, real: Set<String>, limit: Int = 3) -> [String] {
    KeySpaceCorrector.candidates(
      keys: keys, method: method, env: env,
      isReal: { real.contains($0) }, limit: limit)
  }

  func testDropsExtraKeyTelex() {
    XCTAssertEqual(run("nguwowifi", .Telex, real: ["người"]), ["người"])
  }

  func testDropsExtraKeyVNI() {
    XCTAssertEqual(run("ngu7o7i2i", .VNI, real: ["người"]), ["người"])
  }

  func testSwapsAdjacentKeysTelex() {
    // `tfhi` → đảo `fh` → `thfi` → "thì"
    XCTAssertEqual(run("tfhi", .Telex, real: ["thì"]), ["thì"])
  }

  func testSwapsAdjacentKeysVNI() {
    // `t2hi` → đảo `2h` → `th2i` → "thì"
    XCTAssertEqual(run("t2hi", .VNI, real: ["thì"]), ["thì"])
  }

  func testDoesNotIncludeOriginalResult() {
    // Gõ gốc đã ra "học": không trả lại chính nó.
    XCTAssertEqual(run("hocj", .Telex, real: ["học"]), [])
  }

  func testNoDuplicates() {
    // Nhiều biến thể phím có thể cho cùng một chữ; mỗi chữ chỉ xuất hiện một lần.
    let result = run("toanns", .Telex, real: ["toán"])
    XCTAssertEqual(result.count, Set(result).count)
    XCTAssertTrue(result.contains("toán"))
  }

  func testRespectsLimit() {
    // `bnas`: bỏ `n` → "bá"; đảo `na` → "bán".
    let real: Set<String> = ["bá", "bán"]
    XCTAssertEqual(run("bnas", .Telex, real: real, limit: 10), ["bá", "bán"])
    XCTAssertEqual(run("bnas", .Telex, real: real, limit: 1), ["bá"])
    XCTAssertEqual(run("bnas", .Telex, real: real, limit: 0), [])
  }

  func testEmptyWhenNoCandidates() {
    XCTAssertEqual(run("nguwowifi", .Telex, real: []), [])
    XCTAssertEqual(run("xyz", .Telex, real: ["người"]), [])
    XCTAssertEqual(run("", .Telex, real: ["người"]), [])
    XCTAssertEqual(run("a", .Telex, real: ["a"]), [])
  }
}
