import XCTest

@testable import VKeyCore
@testable import vkey

/// Chia cụm bằng quy hoạch động và điểm biên của ứng viên (`PhraseSegmenter`).
final class PhraseSegmenterTests: XCTestCase {
  private func freq(_ table: [String: Int]) -> ([String]) -> Int {
    { table[$0.joined(separator: " ")] ?? 0 }
  }

  func testPhraseValueGrowsWithLengthAndFrequency() {
    XCTAssertEqual(PhraseSegmenter.phraseValue(length: 2, frequency: 100), 2, accuracy: 1e-9)
    XCTAssertEqual(PhraseSegmenter.phraseValue(length: 3, frequency: 100), 4, accuracy: 1e-9)
    XCTAssertEqual(PhraseSegmenter.phraseValue(length: 4, frequency: 100), 6, accuracy: 1e-9)
    XCTAssertGreaterThan(
      PhraseSegmenter.phraseValue(length: 2, frequency: 500), PhraseSegmenter.phraseValue(length: 2, frequency: 100))
  }

  func testBestSegmentationPicksHighestTotal() {
    let f = freq(["a b": 100, "b c": 100, "a b c d": 100])
    // "a b c d" (6) thắng "a b | c d"? (không có "c d") và "a | b c | d" (2).
    let seg = PhraseSegmenter.best(["a", "b", "c", "d"], phraseFrequency: f)
    XCTAssertEqual(seg.score, 6, accuracy: 1e-9)
    XCTAssertEqual(seg.lastSegmentLength, 4)
    XCTAssertEqual(PhraseSegmenter.best(["x", "y"], phraseFrequency: f).score, 0)
  }

  func testClosedPhraseGivesNoGainToOverlappingCandidate() {
    // "học sinh" đã trọn cụm: "viên" ghép với "sinh" phải phá cụm cũ → điểm biên ≈ 0.
    let f = freq(["học sinh": 300, "sinh viên": 300, "học sinh giỏi": 100])
    let ctx = ["học", "sinh"]
    let ctxScore = PhraseSegmenter.best(ctx, phraseFrequency: f).score
    let vien = PhraseSegmenter.gain(of: "viên", after: ctx, contextScore: ctxScore, phraseFrequency: f)
    XCTAssertLessThan(vien.gain, PhraseSegmenter.minimumMatchGain)
    // Nối dài cụm đang mở ("học sinh giỏi") thì được cộng.
    let gioi = PhraseSegmenter.gain(of: "giỏi", after: ctx, contextScore: ctxScore, phraseFrequency: f)
    XCTAssertGreaterThanOrEqual(gioi.gain, PhraseSegmenter.minimumMatchGain)
    XCTAssertEqual(gioi.phraseLength, 3)
  }

  func testRankUsesMarginalGainAndFrequency() {
    let variants: [(word: String, edit: KeySpaceCorrector.Edit)] = [("x", .dropDuplicate), ("y", .dropDuplicate)]
    let lookup = TypoCorrector.Lookup(
      frequency: { ["x": 500, "y": 500][$0] ?? 0 },
      containsPhrase: { _ in false },
      phraseFrequency: freq(["o p": 300, "p x": 300, "q y": 100]))
    // "o p" đã trọn cụm → "x" (ghép "p x") không được ưu tiên: hai ứng viên hoà → không chắc.
    let r = TypoCorrector.rank(typedVariants: variants, leftContext: ["o", "p"], lookup: lookup)
    XCTAssertFalse(r.isConfident)
    XCTAssertEqual(r.best?.context, ContextMatch.none)
    // Không có cụm trước: "p x" khớp bigram.
    let fresh = TypoCorrector.rank(typedVariants: variants, leftContext: ["p"], lookup: lookup)
    XCTAssertEqual(fresh.best?.word, "x")
    XCTAssertEqual(fresh.best?.context, .bigram)
    XCTAssertTrue(fresh.isConfident)
  }

  func testFourSyllablePhraseUsesThreeContextWords() {
    let variants: [(word: String, edit: KeySpaceCorrector.Edit)] = [("x", .dropDuplicate), ("y", .dropDuplicate)]
    let lookup = TypoCorrector.Lookup(
      frequency: { ["x": 500, "y": 500][$0] ?? 0 },
      containsPhrase: { _ in false },
      phraseFrequency: freq(["m n o y": 100]))
    let r = TypoCorrector.rank(typedVariants: variants, leftContext: ["m", "n", "o"], lookup: lookup)
    XCTAssertEqual(r.best?.word, "y")
    XCTAssertEqual(r.best?.context, .trigram)
  }

  func testOpenPhrasePrefixIsSmallNudgeOnly() {
    let variants: [(word: String, edit: KeySpaceCorrector.Edit)] = [("x", .dropDuplicate), ("y", .dropDuplicate)]
    let lookup = TypoCorrector.Lookup(
      frequency: { ["x": 500, "y": 500][$0] ?? 0 },
      containsPhrase: { _ in false },
      isPhrasePrefix: { $0 == ["p", "y"] })
    let r = TypoCorrector.rank(typedVariants: variants, leftContext: ["p"], lookup: lookup)
    XCTAssertEqual(r.best?.word, "y")
    XCTAssertEqual(r.best?.context, ContextMatch.none)
    XCTAssertFalse(r.isConfident, "tiền tố cụm chỉ đổi thứ tự, không đủ để tự thay")
  }
}

private typealias ContextMatch = TypoCorrector.ContextMatch
