import CryptoKit
import XCTest
@testable import VKeyCore
import VKeyPhraseTable
@testable import vkey

/// `CompactPhraseTable` (GĐ6) phải trả ĐÚNG như bản `[String: Int]` + `Set<String>` cũ của
/// `AutocorrectDictionary`. Trọng tài ở đây dựng lại hai bảng cũ theo đúng luật nạp cũ.
final class CompactPhraseTableTests: XCTestCase {

  /// Luật nạp cũ (`AutocorrectDictionary` trước GĐ6), dựng bằng `Dictionary` / `Set`.
  private struct Reference {
    var phrases: [String: Int] = [:]
    var prefixes = Set<String>()
    /// Từng dòng hợp lệ: âm tiết gốc trong tệp (chưa chuẩn hoá).
    var surfaces: [[String]] = []
    var vocabulary: [String] = []

    init(_ text: String) {
      var vocab = Set<String>()
      for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
        let line = line.hasSuffix("\r") ? line.dropLast() : line
        let parts = line.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
        var value = AutocorrectDictionary.defaultPhraseFrequency
        if parts.count == 2 {
          let digits = parts[1].trimmingCharacters(in: CharacterSet(charactersIn: " \t\r"))
          if let n = Int(digits), n > 0, digits.allSatisfy(\.isASCII) { value = n }
        }
        let raw = parts[0].split(separator: " ").map(String.init)
        var words: [String] = []
        var surface: [String] = []
        for w in raw {
          let key = VietnameseSyllableKey.lookupKey(w)
          guard !key.isEmpty else { continue }
          words.append(key)
          surface.append(w)
          if words.count > AutocorrectDictionary.phraseSyllableRange.upperBound { break }
        }
        guard AutocorrectDictionary.phraseSyllableRange.contains(words.count) else { continue }
        for n in 1 ..< words.count { prefixes.insert(words[0 ..< n].joined(separator: " ")) }
        let key = words.joined(separator: " ")
        phrases[key] = max(phrases[key] ?? 0, value)
        surfaces.append(surface)
        vocab.formUnion(surface)
      }
      vocabulary = vocab.sorted()
    }

    func key(_ surface: [String]) -> String {
      surface.map { VietnameseSyllableKey.lookupKey($0) }.joined(separator: " ")
    }
  }

  private func dictionary(_ text: String) -> AutocorrectDictionary {
    let d = AutocorrectDictionary(syllableTSV: "", phraseText: text)
    d.warmUp()
    return d
  }

  // MARK: - Toàn bộ tệp thật

  /// Cả bảng dựng từ `.txt` lẫn bảng ánh xạ từ `autocorrect-phrases.bin` (đường mặc định
  /// của app) phải trả đúng như `Dictionary` / `Set` cũ.
  func testMatchesDictionaryAndSetOnRealPhraseFile() throws {
    let text = try XCTUnwrap(Bundle.textResource("autocorrect-phrases", withExtension: "txt"))
    let ref = Reference(text)
    XCTAssertGreaterThan(ref.phrases.count, 70_000)
    assertMatches(dictionary(text), ref, "dựng từ .txt")
    let mapped = AutocorrectDictionary()
    mapped.warmUp()
    XCTAssertTrue(mapped.usesPrebuiltPhraseTable, "AutocorrectDictionary() phải dùng autocorrect-phrases.bin")
    assertMatches(mapped, ref, "ánh xạ .bin")
  }

  private func assertMatches(
    _ d: AutocorrectDictionary, _ ref: Reference, _ label: String,
    file: StaticString = #filePath, line: UInt = #line
  ) {

    // Mọi cụm và mọi tiền tố có trong tệp.
    var phraseMismatches: [String] = []
    var prefixMismatches: [String] = []
    for surface in ref.surfaces {
      let expected = ref.phrases[ref.key(surface)] ?? 0
      if d.phraseFrequency(surface) != expected { phraseMismatches.append(surface.joined(separator: " ")) }
      for n in 1 ..< surface.count where !d.isPhrasePrefix(Array(surface[0 ..< n])) {
        prefixMismatches.append(surface[0 ..< n].joined(separator: " "))
      }
    }
    XCTAssertEqual(phraseMismatches.prefix(10), [], "\(label): \(phraseMismatches.count) cụm lệch", file: file, line: line)
    XCTAssertEqual(prefixMismatches.prefix(10), [], "\(label): \(prefixMismatches.count) tiền tố lệch", file: file, line: line)

    // 50.000 tổ hợp ngẫu nhiên (cố định hạt giống) — phần lớn không phải cụm / tiền tố.
    var rng = SplitMix64(seed: 0x6D6)
    var randomMismatches: [String] = []
    var hits = 0
    for _ in 0 ..< 50_000 {
      let n = Int.random(in: 1 ... 4, using: &rng)
      let surface = (0 ..< n).map { _ in ref.vocabulary.randomElement(using: &rng)! }
      let key = ref.key(surface)
      let expectedPhrase = n >= 2 ? (ref.phrases[key] ?? 0) : 0
      let expectedPrefix = n <= 3 && ref.prefixes.contains(key)
      if expectedPhrase > 0 || expectedPrefix { hits += 1 }
      if d.phraseFrequency(surface) != expectedPhrase || d.isPhrasePrefix(surface) != expectedPrefix {
        randomMismatches.append(surface.joined(separator: " "))
      }
    }
    XCTAssertEqual(randomMismatches.prefix(10), [], "\(label): \(randomMismatches.count) tổ hợp ngẫu nhiên lệch", file: file, line: line)
    XCTAssertGreaterThan(hits, 0, "\(label): mẫu ngẫu nhiên phải trúng vài tiền tố", file: file, line: line)

    // Biến đổi cụm thật: bỏ âm tiết cuối / thêm âm tiết / đổi chỗ — gần khoá thật nhất.
    var nearMismatches: [String] = []
    for (i, surface) in ref.surfaces.enumerated() where i % 7 == 0 {
      let variants = [
        Array(surface.dropLast()),
        surface + [ref.vocabulary[i % ref.vocabulary.count]],
        Array(surface.reversed()),
        [surface[0], surface[0]] + surface.dropFirst(),
      ]
      for v in variants where !v.isEmpty {
        let key = ref.key(v)
        let expectedPhrase = AutocorrectDictionary.phraseSyllableRange.contains(v.count) ? (ref.phrases[key] ?? 0) : 0
        let expectedPrefix = v.count <= 3 && ref.prefixes.contains(key)
        if d.phraseFrequency(v) != expectedPhrase || d.isPhrasePrefix(v) != expectedPrefix {
          nearMismatches.append(v.joined(separator: " "))
        }
      }
    }
    XCTAssertEqual(nearMismatches.prefix(10), [], "\(label): \(nearMismatches.count) biến thể lệch", file: file, line: line)
  }

  // MARK: - Tệp dựng sẵn

  private static let phraseBinInRepo = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("vkey/Resources/autocorrect-phrases.bin")

  /// `autocorrect-phrases.bin` phải đúng là ảnh của bảng dựng từ `autocorrect-phrases.txt` hiện
  /// tại. Sinh lại (sau khi đổi `.txt` hay cách chuẩn hoá khoá):
  ///
  ///     TEST_RUNNER_VKEY_UPDATE_PHRASE_BIN=1 xcodebuild -project vkey.xcodeproj -scheme vkey \
  ///       -destination 'platform=macOS' -derivedDataPath /tmp/vkey-dd \
  ///       -only-testing:vkeyTests/CompactPhraseTableTests/testBundledBinaryMatchesText test
  func testBundledBinaryMatchesText() throws {
    let txtURL = try XCTUnwrap(Bundle.resourceURL("autocorrect-phrases", withExtension: "txt"))
    let source = try Data(contentsOf: txtURL)
    let text = try XCTUnwrap(String(data: source, encoding: .utf8))
    let expected = AutocorrectDictionary.phraseTable(fromText: text)
      .serialized(sourceBytes: source.count, sourceSHA256: Array(SHA256.hash(data: source)))

    if ProcessInfo.processInfo.environment["VKEY_UPDATE_PHRASE_BIN"] == "1" {
      try expected.write(to: Self.phraseBinInRepo, options: .atomic)
      print("[phrase-bin] đã ghi \(Self.phraseBinInRepo.path) (\(expected.count) byte)")
      return
    }
    let binURL = try XCTUnwrap(Bundle.resourceURL("autocorrect-phrases", withExtension: "bin"),
                               "thiếu autocorrect-phrases.bin — sinh bằng TEST_RUNNER_VKEY_UPDATE_PHRASE_BIN=1")
    let actual = try Data(contentsOf: binURL)
    XCTAssertTrue(actual == expected,
                  "autocorrect-phrases.bin lệch .txt (\(actual.count) / \(expected.count) byte) — sinh lại bằng TEST_RUNNER_VKEY_UPDATE_PHRASE_BIN=1")
  }

  private func temporaryFile(_ data: Data) throws -> URL {
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent("vkey-phrase-\(UUID().uuidString).bin")
    try data.write(to: url)
    addTeardownBlock { try? FileManager.default.removeItem(at: url) }
    return url
  }

  private static let zeroSHA = [UInt8](repeating: 0, count: 32)

  /// Ghi ra tệp rồi ánh xạ lại: tra y hệt bảng gốc, kể cả bảng rỗng và bảng không có cụm hợp lệ.
  func testRoundTripThroughFile() throws {
    var b = CompactPhraseTable.Builder(expectedPhrases: 0)
    for i in 0 ..< 3_000 {
      b.beginPhrase()
      b.appendWord("x\(i % 300)")
      b.appendWord("y\(i)")
      if i % 3 == 0 { b.appendWord("z\(i % 7)") }
      b.commitPhrase(value: i + 1)
    }
    let built = b.build()
    let url = try temporaryFile(built.serialized(sourceBytes: 1234, sourceSHA256: Self.zeroSHA))
    let mapped = try XCTUnwrap(CompactPhraseTable(mappingFile: url, expectedSourceBytes: 1234))
    XCTAssertTrue(mapped.isMapped)
    XCTAssertFalse(built.isMapped)
    XCTAssertEqual(mapped.phraseCount, built.phraseCount)
    XCTAssertEqual(mapped.prefixCount, built.prefixCount)
    for i in 0 ..< 3_000 {
      let key = i % 3 == 0 ? "x\(i % 300) y\(i) z\(i % 7)" : "x\(i % 300) y\(i)"
      XCTAssertEqual(mapped.value(forKey: key), built.value(forKey: key))
      XCTAssertEqual(mapped.value(forKey: key + "q"), nil)
      XCTAssertEqual(mapped.containsPrefix("x\(i % 300)"), built.containsPrefix("x\(i % 300)"))
      XCTAssertEqual(mapped.containsPrefix("x\(i % 300) y\(i)"), built.containsPrefix("x\(i % 300) y\(i)"))
    }

    for text in ["", "\n", "học\nsinh\t300\n", "a b c d e\n"] {
      let t = AutocorrectDictionary.phraseTable(fromText: text)
      let u = try temporaryFile(t.serialized(sourceBytes: text.utf8.count, sourceSHA256: Self.zeroSHA))
      let m = try XCTUnwrap(CompactPhraseTable(mappingFile: u, expectedSourceBytes: nil), "'\(text)'")
      XCTAssertNil(m.value(forKey: "học sinh"), text)
      XCTAssertNil(m.value(forKey: "a b c d"), text)
      XCTAssertFalse(m.containsPrefix("học"), text)
      XCTAssertFalse(m.containsPrefix("a"), text)
      XCTAssertTrue(m.isEmpty, text)
    }
  }

  /// Tệp thiếu, cụt, sai magic / phiên bản, lệch kích thước `.txt` hay có chỉ số vượt mảng →
  /// `nil` (người gọi dựng lại từ `.txt`), không bao giờ đọc ra ngoài vùng ánh xạ.
  func testRejectsMissingCorruptOrStaleFile() throws {
    let table = AutocorrectDictionary.phraseTable(fromText: "học sinh\t300\nhọc sinh giỏi\t200\nbóng đá\t400\n")
    let good = table.serialized(sourceBytes: 99, sourceSHA256: Self.zeroSHA)
    XCTAssertNotNil(CompactPhraseTable(mappingFile: try temporaryFile(good), expectedSourceBytes: 99))

    let missing = FileManager.default.temporaryDirectory.appendingPathComponent("vkey-không-có-\(UUID()).bin")
    XCTAssertNil(CompactPhraseTable(mappingFile: missing, expectedSourceBytes: nil))
    XCTAssertNil(CompactPhraseTable(mappingFile: try temporaryFile(good), expectedSourceBytes: 100), "lệch kích thước .txt")
    XCTAssertNil(CompactPhraseTable(mappingFile: try temporaryFile(good.prefix(good.count - 1)), expectedSourceBytes: nil), "cụt")
    XCTAssertNil(CompactPhraseTable(mappingFile: try temporaryFile(good + Data([0])), expectedSourceBytes: nil), "thừa byte")
    XCTAssertNil(CompactPhraseTable(mappingFile: try temporaryFile(Data(good.prefix(40))), expectedSourceBytes: nil), "ngắn hơn phần đầu")

    func patched(_ offset: Int, _ value: UInt32) -> Data {
      var d = good
      withUnsafeBytes(of: value.littleEndian) { d.replaceSubrange(offset ..< offset + 4, with: $0) }
      return d
    }
    XCTAssertNil(CompactPhraseTable(mappingFile: try temporaryFile(patched(0, 0)), expectedSourceBytes: nil), "sai magic")
    XCTAssertNil(CompactPhraseTable(mappingFile: try temporaryFile(patched(8, CompactPhraseTable.formatVersion + 1)),
                                    expectedSourceBytes: nil), "sai phiên bản")
    // Ô băm cụm đầu tiên khác 0 trỏ ra ngoài số cụm.
    let phraseCount = table.phraseCount
    let slotsStart = 72 + 4 * ((phraseCount + 1) + phraseCount)
    var corrupt = good
    let slotCount = Int(good.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 60, as: UInt32.self) })
    for k in 0 ..< slotCount {
      let o = slotsStart + 4 * k
      if good.withUnsafeBytes({ $0.loadUnaligned(fromByteOffset: o, as: UInt32.self) }) != 0 {
        withUnsafeBytes(of: UInt32(phraseCount + 1).littleEndian) { corrupt.replaceSubrange(o ..< o + 4, with: $0) }
        break
      }
    }
    XCTAssertNotEqual(corrupt, good)
    XCTAssertNil(CompactPhraseTable(mappingFile: try temporaryFile(corrupt), expectedSourceBytes: nil), "chỉ số vượt mảng")

    // Mọi ô băm khác 0 (giá trị vẫn trong biên): tra khoá vắng mặt sẽ dò mãi — phải bị từ chối.
    var full = good
    for k in 0 ..< slotCount {
      let o = slotsStart + 4 * k
      withUnsafeBytes(of: UInt32(1).littleEndian) { full.replaceSubrange(o ..< o + 4, with: $0) }
    }
    XCTAssertNil(CompactPhraseTable(mappingFile: try temporaryFile(full), expectedSourceBytes: nil), "không còn ô trống")
    // Thiếu một ô (cụm không tra được) cũng là tệp hỏng.
    var missingSlot = good
    for k in 0 ..< slotCount {
      let o = slotsStart + 4 * k
      if good.withUnsafeBytes({ $0.loadUnaligned(fromByteOffset: o, as: UInt32.self) }) != 0 {
        withUnsafeBytes(of: UInt32(0).littleEndian) { missingSlot.replaceSubrange(o ..< o + 4, with: $0) }
        break
      }
    }
    XCTAssertNil(CompactPhraseTable(mappingFile: try temporaryFile(missingSlot), expectedSourceBytes: nil), "thiếu ô")
  }

  // MARK: - Bộ dựng

  func testDuplicateKeepsMaxAndPrefixesSurvive() {
    let d = dictionary("học sinh\t300\nhọc sinh\t480\nhọc sinh\t200\nhoc sinh giỏi\t150\nhọc sinh giỏi\t120\n")
    XCTAssertEqual(d.phraseFrequency(["học", "sinh"]), 480)
    XCTAssertEqual(d.phraseFrequency(["học", "sinh", "giỏi"]), 120)
    XCTAssertEqual(d.phraseFrequency(["hoc", "sinh", "giỏi"]), 150)
    XCTAssertTrue(d.isPhrasePrefix(["học"]))
    XCTAssertTrue(d.isPhrasePrefix(["học", "sinh"]))
    XCTAssertTrue(d.isPhrasePrefix(["hoc", "sinh"]))
    XCTAssertFalse(d.isPhrasePrefix(["học", "sinh", "giỏi"]), "không phải tiền tố THỰC SỰ")
    XCTAssertFalse(d.isPhrasePrefix(["sinh"]))
  }

  /// Tệp có dòng nhưng không có cụm 2–4 âm tiết: ô băm đã cấp nhưng mảng rỗng — tra phải trả
  /// 0 / `false` như bản cũ, không crash (lỗi do lượt rà GĐ6 tìm ra).
  func testFileWithoutValidPhrasesIsEmptyNotCrash() {
    for text in ["\n", "# chú thích\n", "học\nsinh\t300\n", "a b c d e\n\n"] {
      let d = dictionary(text)
      XCTAssertEqual(d.phraseFrequency(["học", "sinh"]), 0, text)
      XCTAssertFalse(d.isPhrasePrefix(["học"]), text)
      XCTAssertFalse(d.isPhrasePrefix(["a", "b"]), text)
      XCTAssertEqual(d.phraseFrequency(["a", "b", "c", "d"]), 0, text)
    }
  }

  func testGrowsFromEmptyAndDiscards() {
    var b = CompactPhraseTable.Builder(expectedPhrases: 0)
    for i in 0 ..< 5_000 {
      b.beginPhrase()
      b.appendWord("a\(i)")
      b.appendWord("b\(i % 97)")
      if i % 10 == 9 {
        b.discardPhrase()
      } else {
        b.commitPhrase(value: i + 1)
      }
    }
    let t = b.build()
    XCTAssertEqual(t.phraseCount, 4_500)
    XCTAssertEqual(t.prefixCount, 4_500)
    for i in 0 ..< 5_000 {
      let expected: Int? = i % 10 == 9 ? nil : i + 1
      XCTAssertEqual(t.value(forKey: "a\(i) b\(i % 97)"), expected)
      XCTAssertEqual(t.containsPrefix("a\(i)"), expected != nil)
    }
    XCTAssertNil(t.value(forKey: ""))
    XCTAssertFalse(t.containsPrefix(""))
    XCTAssertNil(CompactPhraseTable.empty.value(forKey: "a b"))
    XCTAssertFalse(CompactPhraseTable.empty.containsPrefix("a"))
  }
}

/// Bộ sinh số giả ngẫu nhiên cố định hạt giống (lặp lại được giữa các lần chạy).
private struct SplitMix64: RandomNumberGenerator {
  private var state: UInt64
  init(seed: UInt64) { state = seed }
  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }
}
