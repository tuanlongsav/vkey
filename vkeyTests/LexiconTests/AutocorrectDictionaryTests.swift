import XCTest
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
}
