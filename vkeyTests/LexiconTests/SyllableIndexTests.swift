import XCTest
import Defaults
@testable import vkey

final class SyllableIndexTests: XCTestCase {

  private static let lexicon: SyllableIndex = {
    LexiconManager.shared.reload()
    return LexiconManager.shared.syllableIndex()
  }()

  // MARK: - Khoá chuẩn

  func testCanonicalKeyIgnoresTonePositionCaseAndNormalization() {
    let equal: [(String, String)] = [
      ("khỏe", "khoẻ"), ("hòa", "hoà"), ("thủy", "thuỷ"), ("THÌ", "thì"),
      ("Người", "người"),
      ("khoẻ".decomposedStringWithCanonicalMapping, "khoẻ"),
      ("hòa".decomposedStringWithCanonicalMapping, "hoà"),
    ]
    for (a, b) in equal {
      XCTAssertNotNil(SyllableIndex.canonicalKey(a), a)
      XCTAssertEqual(SyllableIndex.canonicalKey(a), SyllableIndex.canonicalKey(b), "\(a) ≠ \(b)")
    }
  }

  func testCanonicalKeyDistinguishesMarks() {
    let distinct = ["ma", "má", "mà", "mả", "mã", "mạ", "mâ", "mă", "da", "đa", "mơ", "mư"]
    let keys = distinct.compactMap(SyllableIndex.canonicalKey)
    XCTAssertEqual(keys.count, distinct.count)
    XCTAssertEqual(Set(keys).count, distinct.count)
  }

  func testCanonicalKeyRejectsNonSyllables() {
    for s in ["", "a b", "a1", "ok!", "má̀", "ж"] {
      XCTAssertNil(SyllableIndex.canonicalKey(s), s)
    }
  }

  // MARK: - Chỉ mục nhỏ

  func testSmallIndexIsRealAndCanReach() {
    let index = SyllableIndex(words: ["tiền", "người", "khoẻ", "hoàn", "giá", "quà", "thì", "đường mòn"])
    XCTAssertTrue(index.isReal("khỏe"))
    XCTAssertTrue(index.isReal("KHOẺ"))
    XCTAssertTrue(index.isReal("mòn"), "từ nhiều âm tiết được tách")
    XCTAssertFalse(index.isReal("khôe"))
    XCTAssertFalse(index.isReal("tien"))

    for partial in ["t", "ti", "tiê", "tìe", "ng", "ngư", "ngươ", "ngươi", "thì", "đ", "đư", "gi", "qu", "hoà", "kho"] {
      XCTAssertTrue(index.canReach(partial), partial)
    }
    for partial in ["thưk", "qưa", "tiá", "ngưa", "x"] {
      XCTAssertFalse(index.canReach(partial), partial)
    }
  }

  func testDenyingRemovesOnlySingleSyllableEntries() {
    let index = SyllableIndex(words: ["má", "mẹ"], denying: ["má", "mẹ con"])
    XCTAssertFalse(index.isReal("má"))
    XCTAssertTrue(index.isReal("mẹ"))
  }

  func testEmptyIndexNeverFlags() {
    XCTAssertTrue(SyllableIndex.empty.isEmpty)
    XCTAssertTrue(SyllableIndex.empty.isReal("xyzw"))
    XCTAssertTrue(SyllableIndex.empty.canReach("xyzw"))
  }

  // MARK: - Từ điển thật

  func testRealLexiconCommonSyllablesBothToneStyles() {
    let index = Self.lexicon
    XCTAssertFalse(index.isEmpty)
    XCTAssertGreaterThan(index.syllableCount, 5_000)
    for s in ["người", "việt", "tiếng", "được", "khoẻ", "khỏe", "hoà", "hòa", "thuỷ", "thủy",
              "quả", "giữa", "nghiêng", "đường", "ư", "à", "ờ", "Hà", "NỘI"] {
      XCTAssertTrue(index.isReal(s), s)
    }
    for s in ["khôe", "taư", "thưk", "qưa"] {
      XCTAssertFalse(index.isReal(s), s)
    }
  }

  func testRealLexiconCanReachTypingPrefixes() {
    let index = Self.lexicon
    for s in ["tìe", "thì", "ngư", "ư", "nguyê", "đ", "gi", "qu", "khoẻ", "hoà", "nghiê", "đươ"] {
      XCTAssertTrue(index.canReach(s), s)
    }
    for s in ["thưk", "qưa", "taư"] {
      XCTAssertFalse(index.canReach(s), s)
    }
  }

  func testLexiconManagerHonoursPersonalAllowList() {
    let snapshot = DefaultsSnapshot(.personalDictionaryEnabled, .userAllowWords)
    defer { snapshot.restore() }
    _ = Self.lexicon
    XCTAssertFalse(LexiconManager.shared.isRealSyllable("taư"))
    Defaults[.personalDictionaryEnabled] = true
    Defaults[.userAllowWords] = ["taư"]
    XCTAssertTrue(LexiconManager.shared.isRealSyllable("taư"))
    XCTAssertTrue(LexiconManager.shared.canReachSyllable("taư"))
    Defaults[.personalDictionaryEnabled] = false
    XCTAssertFalse(LexiconManager.shared.isRealSyllable("taư"))
  }

  // MARK: - Hiệu năng

  func testLookupLatency() {
    let index = Self.lexicon
    let samples = ["người", "khỏe", "tìe", "nguyê", "thưk", "đường", "qưa", "hoàn", "x", "chuyện"]
    let rounds = 20_000
    var hits = 0
    let start = DispatchTime.now().uptimeNanoseconds
    for i in 0..<rounds {
      let s = samples[i % samples.count]
      if index.isReal(s) { hits += 1 }
      if index.canReach(s) { hits += 1 }
    }
    let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start)
    let perLookupMicros = elapsed / Double(rounds * 2) / 1_000
    print("SyllableIndex: \(index.syllableCount) syllables, \(index.reachKeyCount) reach keys, "
          + String(format: "%.3f µs/lookup", perLookupMicros) + " (hits \(hits))")
    XCTAssertLessThan(perLookupMicros, 20)
  }
}
