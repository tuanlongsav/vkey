import XCTest
@testable import VKeyCore
@testable import vkey

/// Bộ nạp cụm của `AutocorrectDictionary`: tần suất, dòng cũ, cụm 4 âm tiết, tiền tố.
final class AutocorrectDictionaryTests: XCTestCase {

  private func makeDictionary(_ phrases: String) -> AutocorrectDictionary {
    let d = AutocorrectDictionary(syllableTSV: "không\t695\nhọc\t500\n", phraseText: phrases)
    d.warmUp()
    return d
  }

  func testPhraseFrequencyReadsTabColumn() {
    let d = makeDictionary("học sinh\t480\nthành phố\t450\n")
    XCTAssertEqual(d.phraseFrequency(["học", "sinh"]), 480)
    XCTAssertEqual(d.phraseFrequency(["thành", "phố"]), 450)
    XCTAssertEqual(d.phraseFrequency(["học", "phố"]), 0, "không phải cụm")
    XCTAssertTrue(d.containsPhrase(["học", "sinh"]))
    XCTAssertFalse(d.containsPhrase(["học", "phố"]))
  }

  func testOldLineWithoutTabGetsFloorFrequency() {
    let d = makeDictionary("học sinh\nthành phố giỏi\n")
    XCTAssertEqual(d.phraseFrequency(["học", "sinh"]), 100)
    XCTAssertEqual(d.phraseFrequency(["thành", "phố", "giỏi"]), 100)
    XCTAssertTrue(d.containsPhrase(["học", "sinh"]))
  }

  func testMixedOldAndNewLinesAndBadNumber() {
    let d = makeDictionary("học sinh\t300\nsinh viên\nthành phố\tabc\nnhà cửa\t0\n")
    XCTAssertEqual(d.phraseFrequency(["học", "sinh"]), 300)
    XCTAssertEqual(d.phraseFrequency(["sinh", "viên"]), 100)
    XCTAssertEqual(d.phraseFrequency(["thành", "phố"]), 100, "số hỏng → sàn")
    XCTAssertEqual(d.phraseFrequency(["nhà", "cửa"]), 100, "0 không có nghĩa là 'không phải cụm'")
  }

  func testFourSyllablePhrase() {
    let d = makeDictionary("ai biết phận nấy\t100\nđộng vật có vú\t491\n")
    XCTAssertEqual(d.phraseFrequency(["động", "vật", "có", "vú"]), 491)
    XCTAssertEqual(d.phraseFrequency(["ai", "biết", "phận", "nấy"]), 100)
    XCTAssertTrue(d.containsPhrase(["động", "vật", "có", "vú"]))
    XCTAssertEqual(d.phraseFrequency(["động", "vật", "có"]), 0, "tiền tố không phải cụm")
  }

  func testLengthLimits() {
    let d = makeDictionary("a b c d e\t300\nhọc sinh\t200\n")
    XCTAssertEqual(d.phraseFrequency(["học"]), 0)
    XCTAssertEqual(d.phraseFrequency([]), 0)
    XCTAssertEqual(d.phraseFrequency(["a", "b", "c", "d", "e"]), 0, "5 âm tiết không nhận")
    XCTAssertEqual(d.phraseFrequency(["học", "sinh"]), 200)
  }

  func testPhrasePrefixes() {
    let d = makeDictionary("động vật có vú\t491\nhọc sinh\t300\nhọc sinh giỏi\t200\n")
    XCTAssertTrue(d.isPhrasePrefix(["động"]))
    XCTAssertTrue(d.isPhrasePrefix(["động", "vật"]))
    XCTAssertTrue(d.isPhrasePrefix(["động", "vật", "có"]))
    XCTAssertFalse(d.isPhrasePrefix(["động", "vật", "có", "vú"]), "cả cụm không phải tiền tố thực sự")
    XCTAssertFalse(d.isPhrasePrefix(["vật"]), "không phải tiền tố")
    XCTAssertFalse(d.isPhrasePrefix([]))
    // "học sinh" vừa là cụm vừa là tiền tố của "học sinh giỏi".
    XCTAssertTrue(d.containsPhrase(["học", "sinh"]))
    XCTAssertTrue(d.isPhrasePrefix(["học", "sinh"]))
    XCTAssertFalse(d.isPhrasePrefix(["học", "sinh", "giỏi"]))
  }

  func testKeysAreNormalizedToNFCLowercase() {
    let d = makeDictionary("Học Sinh\t300\n")
    let nfd = "học".decomposedStringWithCanonicalMapping
    XCTAssertEqual(d.phraseFrequency([nfd, "SINH"]), 300)
    XCTAssertTrue(d.isPhrasePrefix([nfd]))
  }

  func testPhraseLookupNeverBlocksBeforeLoad() {
    let slow: () -> String = {
      Thread.sleep(forTimeInterval: 0.5)
      return "học sinh\t300\n"
    }
    let d = AutocorrectDictionary(syllableTSV: "", phraseText: slow())
    let start = Date()
    XCTAssertEqual(d.phraseFrequency(["học", "sinh"]), 0, "chưa nạp → coi như không có dữ liệu")
    XCTAssertFalse(d.isPhrasePrefix(["học"]))
    XCTAssertLessThan(Date().timeIntervalSince(start), 0.2, "không chờ phân tích tệp")
    d.warmUp()
    XCTAssertEqual(d.phraseFrequency(["học", "sinh"]), 300)
    XCTAssertTrue(d.isPhrasePrefix(["học"]))
  }

  func testBundledPhraseFileLoadsWithFrequencies() {
    let d = AutocorrectDictionary()
    d.warmUp()
    XCTAssertGreaterThan(d.phraseFrequency(["thành", "phố"]), 100)
    XCTAssertGreaterThan(d.phraseFrequency(["động", "vật", "có", "vú"]), 100)
    XCTAssertTrue(d.isPhrasePrefix(["động", "vật", "có"]))
  }

  func testOldAndNewToneStylesShareMaxFrequencyForSyllablesAndPhrases() {
    let d = AutocorrectDictionary(
      syllableTSV: "tụy\t393\ntuỵ\t100\nhòa\t579\nhoà\t485\n",
      phraseText: "buổi hòa nhạc\t350\nbiên hoà\t288\nbiên hòa\t400\n"
    )
    d.warmUp()
    XCTAssertEqual(d.frequency("tuỵ"), 393, "biến thể kiểu mới lấy tần suất cao nhất")
    XCTAssertEqual(d.frequency("tụy"), 393)
    XCTAssertEqual(d.frequency("hoà"), 579)
    XCTAssertEqual(d.phraseFrequency(["buổi", "hoà", "nhạc"]), 350, "cụm chỉ lưu kiểu cũ vẫn khớp kiểu mới")
    XCTAssertTrue(d.isPhrasePrefix(["buổi", "hoà"]))
    XCTAssertEqual(d.phraseFrequency(["biên", "hoà"]), 400, "hai biến thể gộp lấy max")
    XCTAssertEqual(d.phraseFrequency(["biên", "hòa"]), 400)
  }

  func testVniNumericTokenDoesNotCollideWithCanonicalToneKey() {
    let d = AutocorrectDictionary(syllableTSV: "tín\t550\nhòa\t579\n", phraseText: "")
    d.warmUp()
    XCTAssertEqual(d.frequency("tín"), 550)
    XCTAssertEqual(d.frequency("tin1"), 0, "chuỗi có số VNI không được đụng khoá 'tin1' của 'tín'")
    XCTAssertEqual(d.frequency("hoa2"), 0)
  }

  func testBundledDictionaryUnifiesOldAndNewTone() {
    let d = AutocorrectDictionary()
    d.warmUp()
    XCTAssertGreaterThan(d.frequency("tuỵ"), 100, "tuỵ không còn bị rớt sàn 100")
    XCTAssertEqual(d.frequency("tuỵ"), d.frequency("tụy"))
    XCTAssertGreaterThan(d.phraseFrequency(["bị", "đe", "doạ"]), 100, "khớp 'bị đe dọa' kiểu cũ")
    XCTAssertEqual(d.phraseFrequency(["thuỵ", "sĩ"]), d.phraseFrequency(["thụy", "sĩ"]))
    XCTAssertGreaterThan(d.phraseFrequency(["thuỵ", "sĩ"]), 100)
    XCTAssertEqual(d.phraseFrequency(["biên", "thuỷ"]), d.phraseFrequency(["biên", "thủy"]))
  }

  func testBundledDictionaryHasNoCleanedGarbageOrEnglishLeaks() {
    let d = AutocorrectDictionary()
    d.warmUp()

    let removedSyllables = [
      "đuờng", "truờng", "thuơng", "thưọng", "hìinh", "sìi", "côống",
      "aỏi", "biêt", "gièy", "gỵa", "lâp", "lŏàn", "têt",
      "tươì",
      "internet", "trust", "chocolate", "video", "radio", "trackpad", "transistor",
      "ă", "â", "ỵ",
    ]
    for bad in removedSyllables {
      XCTAssertFalse(d.containsSyllable(bad), "'\(bad)' không được còn trong autocorrect-syllables.tsv")
    }

    // Các lỗi đặt dấu sai vị trí có cùng khoá chuẩn với âm tiết thật (`gịa` ≡ `giạ`, `rià` ≡ `rìa`...)
    // nên `d.containsSyllable` cố tình khớp qua khoá chuẩn; kiểm tra trực tiếp dạng viết thô trong tệp.
    let rawSyllables = Set(
      (Bundle.textResource("autocorrect-syllables", withExtension: "tsv") ?? "")
        .utf8.split(separator: 0x0A)
        .compactMap { line -> String? in
          let s = Substring(line)
          guard let tab = s.firstIndex(of: "\t") else { return nil }
          return String(s[..<tab])
        }
    )
    for badToneSpelling in ["gịa", "ngóeo", "ngươí", "rià", "sóoc", "tơì", "tươì"] {
      XCTAssertFalse(rawSyllables.contains(badToneSpelling),
                     "'\(badToneSpelling)' không được xuất hiện nguyên văn trong autocorrect-syllables.tsv")
    }

    let rawPhrases = Set(
      (Bundle.textResource("autocorrect-phrases", withExtension: "txt") ?? "")
        .utf8.split(separator: 0x0A)
        .map { line -> String in
          let s = Substring(line)
          return String(s.firstIndex(of: "\t").map { s[..<$0] } ?? s)
        }
    )
    for badTonePhrase in ["giặt gịa", "áo tơì", "ăn sống nuốt tươì"] {
      XCTAssertFalse(rawPhrases.contains(badTonePhrase),
                     "'\(badTonePhrase)' không được xuất hiện nguyên văn trong autocorrect-phrases.txt")
    }

    let removedPhrases: [[String]] = [
      ["the", "internet"],
      ["cam", "đuờng"],
      ["chân", "gièy", "chân", "dép"],
      ["giặt", "gỵa"],
      ["hắc", "lŏàn"],
      ["lâp", "tâm"],
      ["phi", "truờng"],
      ["siêu", "hìinh", "học"],
      ["áo", "tơì"],
      ["ăn", "sống", "nuốt", "tươì"],
      // Cụm bot sinh học Wikipedia & mảnh cắt cụt đã bị lọc bằng Branching Entropy + C-value + biên hư từ.
      ["hoa", "trong"],
      ["cánh", "cứng", "trong"],
      ["bướm", "đêm", "trong"],
      ["nhện", "trong"],
      ["rêu", "trong"],
      ["quan", "đến"],
      ["cả", "các"],
      ["cho", "mượn", "tại"],
      ["anh", "trai", "của"],
    ]
    for phrase in removedPhrases {
      XCTAssertFalse(d.containsPhrase(phrase), "'\(phrase.joined(separator: " "))' không được còn trong autocorrect-phrases.txt")
    }

    // Các từ/cụm tiếng Việt hợp lệ có dạng biên và từ ghép hiện đại từ viwiktionary phải có mặt.
    for valid in ["cứu", "lưu", "boong", "xoong", "huơ", "thuở", "axit", "oxy", "clo", "kali", "nitrat"] {
      XCTAssertTrue(d.containsSyllable(valid), "'\(valid)' phải được giữ")
    }
    for validPhrase in [
      ["ề", "à"], ["ồ", "ề"], ["ộ", "ệ"], ["y", "tế"], ["học", "sinh", "giỏi"],
      ["an", "ninh", "mạng"], ["an", "sinh", "xã", "hội"], ["an", "toàn", "dữ", "liệu"],
      ["an", "toàn", "giao", "thông"], ["nước", "mặt"],
    ] {
      XCTAssertTrue(d.containsPhrase(validPhrase), "'\(validPhrase.joined(separator: " "))' phải được giữ")
    }
  }

  /// Tệp cụm đóng gói trong app không được chứa hai dòng trùng khoá chuẩn (biến thể dấu cũ/mới).
  func testBundledPhraseFileHasNoCanonicalToneDuplicates() throws {
    let raw = try XCTUnwrap(Bundle.textResource("autocorrect-phrases", withExtension: "txt"))
    var seen = Set<String>()
    seen.reserveCapacity(80_000)
    var duplicates: [String] = []
    for rawLine in raw.utf8.split(separator: 0x0A) {
      let line = Substring(rawLine)
      let phrasePart = line.firstIndex(of: "\t").map { line[..<$0] } ?? line
      let key = VietnameseSyllableKey.phraseLookupKey(from: String(phrasePart))
      guard !key.isEmpty else { continue }
      if !seen.insert(key).inserted {
        duplicates.append(String(phrasePart))
        if duplicates.count >= 5 { break }
      }
    }
    XCTAssertTrue(duplicates.isEmpty, "autocorrect-phrases.txt còn dòng trùng khoá chuẩn: \(duplicates)")
  }

  /// Tệp dùng xuống dòng CRLF (`\r\n`) vẫn phải tách dòng đúng cho cả âm tiết lẫn cụm.
  func testHandlesCRLFLineEndingsForSyllablesAndPhrases() {
    let d = AutocorrectDictionary(
      syllableTSV: "không\t695\r\nhọc\t500\r\nsinh\t420\r\n",
      phraseText: "học sinh\t480\r\nthành phố\t450\r\nnhà cửa\r\n"
    )
    d.warmUp()
    XCTAssertEqual(d.frequency("không"), 695)
    XCTAssertEqual(d.frequency("học"), 500)
    XCTAssertEqual(d.frequency("sinh"), 420)
    XCTAssertEqual(d.phraseFrequency(["học", "sinh"]), 480)
    XCTAssertEqual(d.phraseFrequency(["thành", "phố"]), 450)
    XCTAssertEqual(d.phraseFrequency(["nhà", "cửa"]), 100)
    XCTAssertTrue(d.isPhrasePrefix(["thành"]))
  }
}
