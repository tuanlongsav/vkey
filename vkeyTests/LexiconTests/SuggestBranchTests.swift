import Defaults
import XCTest

@testable import VKeyCore
@testable import vkey

/// 6.0 GĐ2.2 — nhánh `.suggest` không còn quét Levenshtein cả từ điển trên đường gõ:
/// chỉ tra từ khớp duy nhất (bảng băm dạng gập dấu), và chỉ khi bật tự áp.
final class SuggestBranchTests: SpellResetTestCase {
  /// Từ điển giả: đếm số lần tra gợi ý.
  private final class CountingLexicon: SpellLexicon {
    var lookups = 0
    var match: String?
    func isVietnameseWord(_ word: String) -> Bool { false }
    func isEnglishWord(_ word: String) -> Bool { false }
    func shouldKeepVietnamese(_ word: String) -> Bool { false }
    func shouldApplyLegacyRestore(transformed: String, rawInput: String) -> Bool { false }
    func hasEnglishReference(_ word: String) -> Bool { false }
    func confidentSuggestion(for word: String) -> String? {
      lookups += 1
      return match
    }
  }

  func testLookupOnlyWhenAutoApplyIsOn() {
    let lexicon = CountingLexicon()
    lexicon.match = "người"
    let engine = SpellDecisionEngine(lexicon: lexicon)
    let off = SpellDecisionConfig(autoApplyTypoCorrection: false)
    XCTAssertEqual(engine.evaluate(rawInput: "nguoi", transformed: "nguoi", needsRecovery: true, config: off), .suggest([]))
    XCTAssertEqual(lexicon.lookups, 0, "tắt tự áp → không tra")

    let on = SpellDecisionConfig(autoApplyTypoCorrection: true)
    XCTAssertEqual(
      engine.evaluate(rawInput: "nguoi", transformed: "nguoi", needsRecovery: true, config: on),
      .suggest([SuggestionCandidate(word: "người", score: 1.0)]))
    XCTAssertEqual(lexicon.lookups, 1)

    lexicon.match = nil
    XCTAssertEqual(engine.evaluate(rawInput: "thih", transformed: "thih", needsRecovery: true, config: on), .suggest([]))
  }

  func testSuggestActionUnchanged() {
    // Hành vi tự áp: một từ khớp → thay (giữ hoa/thường); không có → không đụng; tắt tự áp → không đụng.
    let one = SpellDecision.suggest([SuggestionCandidate(word: "người", score: 1.0)])
    func act(_ d: SpellDecision, _ current: String, auto: Bool) -> CommitAction {
      CommitPolicy.action(
        for: d, rawInput: current, current: current, policy: .restoreRaw,
        autoApplySuggestion: { auto }, isEnglishWord: { _ in false })
    }
    XCTAssertEqual(act(one, "nguoi", auto: true), .replace("người"))
    XCTAssertEqual(act(one, "Nguoi", auto: true), .replace("Người"))
    XCTAssertEqual(act(one, "nguoi", auto: false), CommitAction.none)
    XCTAssertEqual(act(.suggest([]), "thih", auto: true), CommitAction.none)
  }

  /// Bảng băm cho đúng kết quả mà bảng xếp hạng Levenshtein cũ cho qua cổng tự áp.
  func testUniqueFoldedMatchEqualsOldRankingDecision() {
    let service = SuggestionService.shared
    let words = LexiconManager.shared.vietnameseWordsSnapshot().sorted()
    XCTAssertGreaterThan(words.count, 1000)
    var queries = ["thih", "nguoi", "duoc", "khong", "viet", "ma", "tieng", "Nguoi", "  nguoi ",
                   "xyzzy", "", "đươc", "truong", "hoc", "nha", "qwrtp", "a", "ngh", "tôi"]
    // Mẫu đều trên từ điển: chính từ đó, dạng bỏ dấu, và thêm một chữ (khoảng cách 1).
    for word in stride(from: 0, to: words.count, by: max(1, words.count / 30)).map({ words[$0] }) {
      queries.append(word)
      queries.append(word.vietnameseFolded)
      queries.append(word.vietnameseFolded + "h")
    }
    var hits = 0
    for q in queries {
      let old = CommitPolicy.uniqueConfidentSuggestion(service.suggest(word: q, limit: 5))?.word
      let new = service.uniqueFoldedMatch(for: q)
      XCTAssertEqual(new, old, "'\(q)'")
      if new != nil { hits += 1 }
    }
    XCTAssertGreaterThan(hits, 3, "mẫu phải có ca tự áp")
  }

  /// Đường nhanh thuần Swift của `vietnameseFolded` phải khớp tuyệt đối bản `Foundation`
  /// trên toàn bộ từ điển VN và các chuỗi biên (NFD, HOA, ký tự châu Âu, số, khoảng trắng).
  func testVietnameseFoldedFastPathMatchesFoundationAcrossAllDictionaryWords() {
    let locale = Locale(identifier: "vi_VN")
    func referenceFold(_ s: String) -> String {
      s.replacingOccurrences(of: "đ", with: "d")
        .replacingOccurrences(of: "Đ", with: "d")
        .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: locale)
    }

    let words = LexiconManager.shared.vietnameseWordsSnapshot()
    XCTAssertGreaterThan(words.count, 7000)
    for w in words {
      XCTAssertEqual(w.vietnameseFolded, referenceFold(w), "lệch vietnameseFolded ở '\(w)'")
    }

    let extras = [
      "", "Đường", "NGHIÊNG", "tiếng".decomposedStringWithCanonicalMapping,
      "hòa".decomposedStringWithCanonicalMapping, "e\u{0301}\u{0302}",
      "café", "naïve", "über", "hà nội", "tin1", "e-mail", "áà", "hello", "HELLO",
    ]
    for s in extras {
      XCTAssertEqual(s.vietnameseFolded, referenceFold(s), "lệch vietnameseFolded ở '\(s)'")
    }
  }
}
