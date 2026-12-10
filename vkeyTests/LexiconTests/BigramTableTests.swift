import XCTest

@testable import VKeyCore
@testable import vkey

/// `BigramTable`: đọc định dạng `autocorrect-bigrams.bin` (bảng dựng tay) và bảng thật trong bundle.
final class BigramTableTests: XCTestCase {
  /// Dựng tệp đúng định dạng từ âm tiết + cặp (count thật, lượng tử hoá như `Tools/count_bigrams.py`).
  static func makeTable(
    vocabulary: [String], unigram: [UInt32], pairs: [(Int, Int, Int)], totalTokens: UInt64, minCount: UInt32
  ) -> Data {
    var vocab = Data()
    for word in vocabulary { vocab.append(contentsOf: Array(word.utf8) + [0x0A]) }
    while vocab.count % 4 != 0 { vocab.append(0) }
    var out = Data()
    func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { out.append(contentsOf: $0) } }
    func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { out.append(contentsOf: $0) } }
    out.append(contentsOf: Array("VKBG".utf8))
    u32(1)
    u32(UInt32(vocabulary.count))
    u32(UInt32(pairs.count))
    withUnsafeBytes(of: totalTokens.littleEndian) { out.append(contentsOf: $0) }
    u32(minCount)
    u32(UInt32(vocab.count))
    out.append(vocab)
    unigram.forEach(u32)
    let sorted = pairs.sorted { ($0.0, $0.1) < ($1.0, $1.1) }
    var offset: UInt32 = 0
    for row in 0...vocabulary.count {
      u32(offset)
      offset += UInt32(sorted.filter { $0.0 == row }.count)
    }
    for pair in sorted { u16(UInt16(pair.1)) }
    for pair in sorted { out.append(UInt8(min(255, (log2(Double(pair.2)) * 8).rounded()))) }
    return out
  }

  private func sample() -> BigramTable {
    // 0 "gia", 1 "ga", 2 "quốc", 3 "hoà" (kiểu dấu mới), 4 "xoong" (hiếm).
    let data = Self.makeTable(
      vocabulary: ["gia", "ga", "quốc", "hoà", "xoong"],
      unigram: [50_000, 20_000, 40_000, 30_000, 10],
      pairs: [(2, 0, 9_000), (3, 0, 200)],
      totalTokens: 10_000_000, minCount: 5)
    return BigramTable(data: data)!
  }

  func testPresentPairGivesPositivePMIAndCount() throws {
    let table = sample()
    XCTAssertEqual(table.vocabularyCount, 5)
    XCTAssertEqual(table.pairCount, 2)
    XCTAssertEqual(table.duplicateKeys, 0)
    guard case .present(let pmi, let count) = table.association("quốc", "gia") else {
      return XCTFail("quốc gia phải có")
    }
    XCTAssertEqual(Double(count), 9_000, accuracy: 9_000 * 0.05)
    // log2(9000 · 1e7 / (4e4 · 5e4)) ≈ 5.49
    XCTAssertEqual(pmi, 5.49, accuracy: 0.1)
  }

  func testAbsentPairBetweenCommonSyllablesIsNegativeEvidence() {
    // E = 4e4 · 2e4 / 1e7 = 80 > minCount 5 → cận trên log2(5/80) = −4.
    XCTAssertEqual(sample().association("quốc", "ga"), .absent(bound: -4))
  }

  func testUnknownSyllableOrRareAbsenceIsUnknown() {
    let table = sample()
    XCTAssertEqual(table.association("quốc", "zzz"), .unknown)
    // E = 2e4 · 10 / 1e7 = 0,02 ≤ minCount: vắng mặt không nói lên gì.
    XCTAssertEqual(table.association("ga", "xoong"), .unknown)
    // E = 2e4 · 3e4 / 1e7 = 60 > 5: vắng là bằng chứng âm.
    XCTAssertEqual(table.association("ga", "hoà").score, log2(5.0 / 60), accuracy: 1e-9)
  }

  func testLookupIgnoresCaseNormalizationAndTonePlacement() {
    let table = sample()
    XCTAssertNotNil(table.count("Hòa", "GIA"), "dấu kiểu cũ, chữ hoa vẫn tra ra cặp hoà gia")
    XCTAssertNotNil(table.count("ho\u{0300}a", "gia"), "NFD")
    XCTAssertNil(table.count("gia", "quốc"), "cặp có thứ tự")
  }

  func testCorruptDataIsRejected() {
    var data = Self.makeTable(
      vocabulary: ["gia"], unigram: [1], pairs: [], totalTokens: 1, minCount: 2)
    XCTAssertNotNil(BigramTable(data: data))
    data.removeLast()
    XCTAssertNil(BigramTable(data: data))
    XCTAssertNil(BigramTable(data: Data("VKBX".utf8)))
    XCTAssertTrue(BigramTable.empty.isEmpty)
    XCTAssertEqual(BigramTable.empty.association("quốc", "gia"), .unknown)
  }

  /// Bảng thật trong bundle: khoá không trùng, cặp phổ biến có, cặp lạc vắng.
  func testBundledTable() throws {
    let dictionary = AutocorrectDictionary.shared
    dictionary.warmUp()
    let table = dictionary.bigramTable
    try XCTSkipIf(table.isEmpty, "chưa có Resources/autocorrect-bigrams.bin")
    XCTAssertEqual(table.duplicateKeys, 0)
    XCTAssertGreaterThan(table.vocabularyCount, 7_000)
    for (a, b) in [("quốc", "gia"), ("quan", "trọng"), ("học", "sinh"), ("việt", "nam"), ("công", "ty")] {
      guard case .present(let pmi, let count) = table.association(a, b) else {
        XCTFail("\(a) \(b) phải có trong bảng"); continue
      }
      XCTAssertGreaterThan(count, 1_000, "\(a) \(b)")
      XCTAssertGreaterThan(pmi, 3, "\(a) \(b)")
    }
    XCTAssertGreaterThan(
      table.association("quan", "trọng").score, table.association("quan", "trong").score + 2)
    XCTAssertLessThan(table.association("quốc", "ga").score, 0)
  }
}
