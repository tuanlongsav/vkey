//
//  CoreBoundaryTests.swift
//  vkeyTests
//

import XCTest

/// Ranh giới của gói `VKeyCore`: chỉ được `import Foundation`.
///
/// Gói không khai phụ thuộc nào, nên `import Defaults` hay `import vkey` trong gói đã là
/// lỗi BIÊN DỊCH. Framework hệ thống (`AppKit`, `CoreGraphics`, `SwiftUI`…) thì SwiftPM
/// không chặn được — test này khoá phần đó ở mức nguồn.
final class CoreBoundaryTests: XCTestCase {
  func testCorePackageImportsOnlyFoundation() throws {
    let sources = vkeyRepoRootURL().appendingPathComponent("Packages/VKeyCore/Sources/VKeyCore")
    guard let walker = FileManager.default.enumerator(atPath: sources.path) else {
      throw XCTSkip("không đọc được \(sources.path) — lưới bổ sung, bỏ qua")
    }
    var fileCount = 0
    var offenders: [String] = []
    for case let rel as String in walker where rel.hasSuffix(".swift") {
      fileCount += 1
      let text = try String(contentsOf: sources.appendingPathComponent(rel), encoding: .utf8)
      for (n, line) in text.components(separatedBy: "\n").enumerated() {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard let range = t.range(of: #"^(@\w+(\([^)]*\))?\s+)*import\s+(\w+\s+)?[\w.]+"#, options: .regularExpression)
        else { continue }
        let module = t[range].split(separator: " ").last.map(String.init) ?? ""
        if module != "Foundation" { offenders.append("\(rel):\(n + 1): \(t)") }
      }
    }
    XCTAssertGreaterThan(fileCount, 20, "không thấy nguồn của VKeyCore ở \(sources.path)")
    XCTAssertEqual(offenders, [], "VKeyCore chỉ được import Foundation (ranh giới lõi thuần)")
  }
}
