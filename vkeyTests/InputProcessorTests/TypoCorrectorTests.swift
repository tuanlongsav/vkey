import Defaults
import XCTest

@testable import vkey

/// Tự sửa gõ thừa / lặp phím + ngữ cảnh 2–3 từ (`TypoCorrector`, nhánh `.correctTypo`).
final class TypoCorrectorTests: SpellResetTestCase {
  override func setUp() {
    super.setUp()
    Defaults.reset(.autoTypoCorrection)
  }

  // MARK: - Helpers

  private func typed(_ keys: String, _ method: TypingMethods = .Telex, into p: InputProcessor? = nil) -> InputProcessor {
    let p = p ?? InputProcessor(method: method)
    p.newWord(keepContext: true)
    for c in keys { p.push(char: c) }
    return p
  }

  private func action(_ keys: String, _ method: TypingMethods = .Telex) -> InputProcessor.CommitAction {
    typed(keys, method).pendingCommitAction()?.action ?? .none
  }

  private func pressKey(_ p: InputProcessor, _ code: UInt16) {
    let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: true)!
    event.flags = []
    _ = p.handleEvent(event: event)
  }

  private static let spaceKey: UInt16 = 49
  private static let periodKey: UInt16 = 47

  /// Gõ lần lượt từng từ, mỗi từ kết bằng Space thật (qua `handleEvent`).
  private func commitWords(_ words: [String], _ p: InputProcessor) {
    for w in words {
      for c in w { p.push(char: c) }
      pressKey(p, Self.spaceKey)
    }
  }

  // MARK: - Gõ thừa / lặp phím → âm tiết thật

  func testRepeatedKeysTelex() {
    XCTAssertEqual(action("khoongg"), .replace("không"))
    XCTAssertEqual(action("thhanhf"), .replace("thành"))
    XCTAssertEqual(action("khooong"), .replace("không"))
    XCTAssertEqual(action("dduwowcjc"), .replace("được"))
    XCTAssertEqual(action("vieetjj"), .replace("việt"))
    XCTAssertEqual(action("nhuwnggx"), .replace("những"))
    XCTAssertEqual(action("sooongs"), .replace("sống"))
    XCTAssertEqual(action("sinhh"), .replace("sinh"))
    XCTAssertEqual(action("ccon"), .replace("con"))
  }

  func testRepeatedKeysVNI() {
    XCTAssertEqual(action("kho6ngg", .VNI), .replace("không"))
    XCTAssertEqual(action("khong6g", .VNI), .replace("không"))
    XCTAssertEqual(action("d9uo7c5c", .VNI), .replace("được"))
    XCTAssertEqual(action("tin11", .VNI), .replace("tín"))
    XCTAssertEqual(action("naam", .VNI), .replace("nam"))
  }

  func testKeepsCase() {
    XCTAssertEqual(action("Khoongg"), .replace("Không"))
    XCTAssertEqual(action("KHOONGG"), .replace("KHÔNG"))
  }

  func testDecisionIsCorrectTypo() {
    XCTAssertEqual(typed("khoongg").pendingCommitAction()?.decision, .correctTypo("không"))
  }

  // MARK: - Không sửa

  func testDoesNotTouchEnglish() {
    for word in ["coool", "boss", "class", "book", "booking"] {
      if case .replace(let w) = action(word) { XCTFail("'\(word)' bị sửa thành '\(w)'") }
    }
  }

  func testDoesNotTouchRealWords() {
    // Chữ gõ ra đã là âm tiết thật (kể cả khi chuỗi phím có phím lặp) → giữ nguyên.
    for keys in ["hoocj", "laamf", "tooi", "nguwowif"] {
      if case .replace(let w) = action(keys) { XCTFail("'\(keys)' bị sửa thành '\(w)'") }
    }
    if case .replace(let w) = action("trro73", .VNI) { XCTFail("'trro73' (đã là 'trở') bị sửa thành '\(w)'") }
  }

  func testDoesNotTouchCamelCaseOrDigitsOrProperNouns() {
    XCTAssertFalse(InputProcessor.isTypoCorrectionShape("khoOngg", method: .Telex))
    XCTAssertFalse(InputProcessor.isTypoCorrectionShape("khoongg2", method: .Telex))
    XCTAssertTrue(InputProcessor.isTypoCorrectionShape("khong6g", method: .VNI))
    XCTAssertTrue(InputProcessor.isTypoCorrectionShape("KHOONGG", method: .Telex))
    XCTAssertFalse(InputProcessor.isTypoCorrectionShape("kh", method: .Telex))
    // Chữ không dấu, người gõ tự viết hoa → nhiều khả năng tên riêng: không sửa.
    XCTAssertEqual(action("Sinhh"), .none)
    // Phím thô ngắn, âm tiết không đủ phổ biến: không sửa.
    XCTAssertEqual(action("ann"), .none)
  }

  func testRespectsSwitches() {
    withDefault(.autoApplyHighConfidenceSuggestion, false) {
      if case .replace = action("khoongg") { XCTFail("tắt tự áp gợi ý thì không tự thay") }
    }
    withDefault(.autoTypoCorrection, false) {
      if case .replace = action("khoongg") { XCTFail("tắt tự sửa lỗi gõ thì không tự thay") }
    }
    withDefault(.suggestionEnabled, false) {
      if case .replace = action("khoongg") { XCTFail("tắt gợi ý thì không tự thay") }
    }
  }

  // MARK: - Ngữ cảnh bên trái

  func testContextPicksCompoundWord() {
    // Không ngữ cảnh: "cuwwar" mơ hồ giữa "của" / "cửa" → không tự thay.
    if case .replace(let w) = action("cuwwar") { XCTFail("không ngữ cảnh mà vẫn thay thành '\(w)'") }

    let p = InputProcessor(method: .Telex)
    p.newWord()
    commitWords(["nhaf"], p)
    XCTAssertEqual(p.leftContext, ["nhà"])
    _ = typed("cuwwar", into: p)
    XCTAssertEqual(p.pendingCommitAction()?.action, .replace("cửa"))
  }

  func testContextKeepsLastTwoAndResetsAtBoundaries() {
    let p = InputProcessor(method: .Telex)
    p.newWord()
    commitWords(["tooi", "ddi", "hocj"], p)
    XCTAssertEqual(p.leftContext, ["đi", "học"])

    for c in "nhaf" { p.push(char: c) }
    pressKey(p, Self.periodKey)
    XCTAssertEqual(p.leftContext, [], "dấu câu cắt ngữ cảnh")

    commitWords(["tooi"], p)
    XCTAssertEqual(p.leftContext, ["tôi"])
    p.newWord()  // như click chuột / đổi app
    XCTAssertEqual(p.leftContext, [])

    commitWords(["hello"], p)
    XCTAssertEqual(p.leftContext, [], "từ không thuộc từ điển tự sửa cắt ngữ cảnh")
  }

  // MARK: - Xếp hạng thuần (từ điển giả)

  private func lookup(
    freq: [String: Int], phrases: Set<String> = [], personal: PersonalUsage = .empty
  ) -> TypoCorrector.Lookup {
    TypoCorrector.Lookup(
      frequency: { freq[$0] ?? 0 },
      containsPhrase: { phrases.contains($0.joined(separator: " ")) },
      personal: personal)
  }

  func testRankingPrefersRepeatedKeyEdits() {
    let r = TypoCorrector.rank(
      typedVariants: [("bb", .dropKey), ("aa", .dropDuplicate)],
      leftContext: [], lookup: lookup(freq: ["aa": 400, "bb": 400]))
    XCTAssertEqual(r.words, ["aa", "bb"])
    XCTAssertTrue(r.isConfident)
  }

  func testRankingUsesFrequencyAndConfidenceMargin() {
    let close = TypoCorrector.rank(
      typedVariants: [("aa", .dropDuplicate), ("bb", .dropDuplicate)],
      leftContext: [], lookup: lookup(freq: ["aa": 500, "bb": 450]))
    XCTAssertEqual(close.best?.word, "aa")
    XCTAssertFalse(close.isConfident, "cách biệt nhỏ → không chắc")
  }

  func testTrigramBeatsBigramBeatsNone() {
    let variants: [(word: String, edit: KeySpaceCorrector.Edit)] = [("x", .dropDuplicate), ("y", .dropDuplicate)]
    let freq = ["x": 500, "y": 500]
    let bigram = TypoCorrector.rank(
      typedVariants: variants, leftContext: ["p"], lookup: lookup(freq: freq, phrases: ["p y"]))
    XCTAssertEqual(bigram.best?.word, "y")
    XCTAssertEqual(bigram.best?.context, .bigram)
    XCTAssertTrue(bigram.isConfident)

    let trigram = TypoCorrector.rank(
      typedVariants: variants, leftContext: ["o", "p"],
      lookup: lookup(freq: freq, phrases: ["p x", "o p y"]))
    XCTAssertEqual(trigram.best?.word, "y")
    XCTAssertEqual(trigram.best?.context, .trigram)
  }

  func testPersonalUsageOnlyReordersWithinCap() {
    let variants: [(word: String, edit: KeySpaceCorrector.Edit)] = [("x", .dropDuplicate), ("y", .dropDuplicate)]
    let heavy = PersonalUsage(words: ["y": 10_000], phrases: [:])
    let r = TypoCorrector.rank(
      typedVariants: variants, leftContext: [], lookup: lookup(freq: ["x": 500, "y": 500], personal: heavy))
    XCTAssertEqual(r.best?.word, "y", "tần suất cá nhân đổi thứ tự khi hoà")
    XCTAssertFalse(r.isConfident, "nhưng một mình không đủ để tự thay")
  }

  func testUnknownWordsAreDropped() {
    let r = TypoCorrector.rank(
      typedVariants: [("zz", .dropDuplicate)], leftContext: [], lookup: lookup(freq: [:]))
    XCTAssertEqual(r, .empty)
  }

  // MARK: - Biến thể phím

  func testVariantEditClassification() {
    func edits(_ keys: String, _ method: TypingMethods = .Telex) -> [String: KeySpaceCorrector.Edit] {
      Dictionary(
        KeySpaceCorrector.variants(of: Array(keys), markKeys: KeySpaceCorrector.markKeys(for: method))
          .map { (String($0.keys), $0.edit) },
        uniquingKeysWith: { min($0, $1) })
    }
    XCTAssertEqual(edits("khoongg")["khoong"], .dropDuplicate)
    XCTAssertEqual(edits("khoongg")["hoongg"], .dropKey)
    XCTAssertEqual(edits("dduwowcjc")["dduwowcj"], .dropDuplicate, "lặp qua một phím dấu")
    XCTAssertEqual(edits("khong6g", .VNI)["khong6"], .dropDuplicate)
    XCTAssertEqual(edits("sooongs")["soongs"], .dropDuplicate)
    XCTAssertEqual(edits("sooongs")["songs"], .collapseRun)
    XCTAssertEqual(edits("tfhi")["thfi"], .swapAdjacent)
  }
}
