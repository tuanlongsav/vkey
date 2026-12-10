import Defaults
import XCTest

@testable import VKeyCore
@testable import vkey

/// Ba loại sửa mới của `KeySpaceCorrector`: phụ âm đầu sai luật chính tả (tất định), quên
/// một phím dấu và gõ nhầm phím kề (chỉ tự áp khi khớp cụm với ngữ cảnh trái).
final class ExtendedTypoEditTests: SpellResetTestCase {
  private var statsSnapshot: DefaultsSnapshot?

  override func setUp() {
    super.setUp()
    Defaults.reset(.autoTypoCorrection)
    statsSnapshot = DefaultsSnapshot(.statisticsEnabled, .typoCorrectionExceptions)
    Defaults[.statisticsEnabled] = false
    Defaults[.typoCorrectionExceptions] = []
  }

  override func tearDown() {
    statsSnapshot?.restore()
    super.tearDown()
  }

  private static let spaceKey: UInt16 = 49

  private func pressSpace(_ p: InputProcessor) {
    let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(Self.spaceKey), keyDown: true)!
    event.flags = []
    _ = p.handleEvent(event: event)
  }

  /// Hành động khi xuống từ `keys` sau khi đã gõ (và Space) các từ `context`.
  private func action(_ keys: String, after context: [String] = [], _ method: TypingMethods = .Telex) -> CommitAction {
    let p = InputProcessor(method: method)
    p.newWord()
    for w in context {
      for c in w { p.push(char: c) }
      pressSpace(p)
    }
    p.newWord(keepContext: true)
    for c in keys { p.push(char: c) }
    return p.pendingCommitAction()?.action ?? .none
  }

  private func isReplace(_ a: CommitAction) -> Bool {
    if case .replace = a { return true }
    return false
  }

  // MARK: - Phụ âm đầu sai luật

  func testInitialSpellingVariant() {
    func v(_ s: String) -> String? { KeySpaceCorrector.initialSpellingVariant(of: Array(s)).map { String($0) } }
    XCTAssertEqual(v("kais"), "cais")
    XCTAssertEqual(v("KAIS"), "CAIS")
    XCTAssertEqual(v("cem"), "kem")
    XCTAssertEqual(v("cis"), "kis")
    XCTAssertEqual(v("gees"), "ghees")
    XCTAssertEqual(v("ghaf"), "gaf")
    XCTAssertEqual(v("ngir"), "nghir")
    XCTAssertEqual(v("ngeex"), "ngheex")
    XCTAssertEqual(v("nghaf"), "ngaf")
    // Đúng luật / không thuộc các cặp: không có biến thể.
    for ok in ["cais", "kem", "ghees", "gaf", "nghir", "ngaf", "gif", "khi", "che", "chi", "nhaf", "toi", "g"] {
      XCTAssertNil(v(ok), ok)
    }
  }

  func testInitialSpellingIsCorrectedWithoutContext() {
    XCTAssertEqual(action("kais"), .replace("cái"))
    XCTAssertEqual(action("ngir"), .replace("nghỉ"))
    XCTAssertEqual(action("gees"), .replace("ghế"))
    XCTAssertEqual(action("ghaf"), .replace("gà"))
    XCTAssertEqual(action("Kais"), .replace("Cái"), "giữ hoa đầu")
    XCTAssertEqual(action("ka1i", .VNI), .replace("cái"))
  }

  // MARK: - Biến thể tầng mở rộng

  func testExtendedVariants() {
    let telex = Dictionary(
      KeySpaceCorrector.extendedVariants(of: Array("nguoif"), method: .Telex).map { (String($0.keys), $0.edit) },
      uniquingKeysWith: { a, _ in a })
    XCTAssertEqual(telex["nguowif"], .insertMark, "dấu móc sau o")
    XCTAssertEqual(telex["nguoifs"], .insertMark, "phím thanh cuối từ")
    XCTAssertEqual(telex["ngioif"], .adjacentKey, "u → i kề nhau")
    XCTAssertNil(telex["nguoif"], "không gồm chính chuỗi gốc")

    let tieng = Set(KeySpaceCorrector.extendedVariants(of: Array("tieng"), method: .Telex).map { String($0.keys) })
    XCTAssertTrue(tieng.contains("tieeng"), "dấu mũ gõ đúp")

    let vni = Set(KeySpaceCorrector.extendedVariants(of: Array("nguoi2"), method: .VNI).map { String($0.keys) })
    XCTAssertTrue(vni.contains("nguoi27"))
  }

  func testQwertyNeighbors() {
    XCTAssertEqual(Set(QwertyNeighbors.neighbors(of: "a")), Set("qwsz"))
    XCTAssertEqual(Set(QwertyNeighbors.neighbors(of: "s")), Set("adwezx"))
    XCTAssertEqual(Set(QwertyNeighbors.neighbors(of: "m")), Set("njk"))
    XCTAssertEqual(Set(QwertyNeighbors.neighbors(of: "O")), Set("IPKL"))
    XCTAssertEqual(QwertyNeighbors.neighbors(of: "1"), [])
  }

  // MARK: - Chỉ tự áp khi khớp cụm

  func testMissingMarkNeedsPhraseContext() {
    XCTAssertFalse(isReplace(action("nguoif")), "không ngữ cảnh: không đoán")
    XCTAssertEqual(action("nguoif", after: ["con"]), .replace("người"), "con người")
  }

  func testAdjacentKeyNeedsPhraseContext() {
    // `sibh`: `b` kề `n` → "sinh".
    XCTAssertFalse(isReplace(action("sibh")), "không ngữ cảnh: không đoán")
    XCTAssertEqual(action("sibh", after: ["hocj"]), .replace("sinh"), "học sinh")
  }

  func testCollocationCompletesClosedPhrase() {
    // "học sinh" đã trọn cụm; "gioi" (âm tiết chỉ ở mức sàn tần suất) được sửa nhờ cụm hay
    // đi với nhau "học sinh giỏi" (Wikipedia, `Tools/mine_collocations.py`).
    XCTAssertEqual(action("gioi", after: ["hocj", "sinh"]), .replace("giỏi"))
    XCTAssertFalse(isReplace(action("gioi")), "không ngữ cảnh: giữ nguyên")
  }

  func testShortUnmarkedRawNeedsPhraseOrHighFrequency() {
    let engine = SpellDecisionEngine.shared
    var cfg = SpellDecisionConfig()
    cfg.autoTypoCorrection = true
    cfg.autoApplyTypoCorrection = true
    func decide(_ context: TypoCorrector.ContextMatch) -> SpellDecision? {
      let candidate = TypoCorrector.Candidate(
        word: "mai", edit: .adjacentKey, context: context, zipf: 3.5, score: 5)
      var result = TypoCorrector.Result(candidates: [candidate], isConfident: true)
      result.originalIsWord = false
      return engine.unchangedRawTypoDecision(
        rawInput: "mqi", config: cfg, typo: TypoContext(correction: { result }))
    }
    // Phím thô 3 phím, chữ sửa không dấu, Zipf < 4,5: chỉ sửa khi đã khớp cụm.
    XCTAssertEqual(decide(.bigram), .correctTypo("mai"))
    XCTAssertNil(decide(.none))
  }

  func testShortCodesAfterVietnameseAreNotTouched() {
    // Mã / viết tắt 3 chữ sau chữ Việt không được sửa theo cụm.
    for (ctx, code) in [("tieenf", "vnd"), ("gias", "usd"), ("file", "pdf"), ("mas", "sku"),
                        ("tinhr", "hcm"), ("bans", "tmp"), ("thuw", "mcu")] {
      XCTAssertFalse(isReplace(action(code, after: [ctx])), "\(ctx) \(code)")
    }
    // Còn chữ Việt quên dấu thì vẫn sửa theo cụm.
    XCTAssertEqual(action("hoc", after: ["ddaij"]), .replace("học"))
  }

  func testRealWordsAndEnglishAreNotTouched() {
    // Chữ gõ ra đã là âm tiết có thật: không đổi dù ngữ cảnh gợi ý từ khác.
    XCTAssertFalse(isReplace(action("ngoi", after: ["nghir"])), "ngoi là âm tiết thật")
    XCTAssertFalse(isReplace(action("string", after: ["con"])))
    XCTAssertFalse(isReplace(action("phone", after: ["thanhf"])))
    // Hoa đầu do người gõ giữa câu (có thể là tên riêng): sửa phỏng đoán không áp.
    XCTAssertFalse(isReplace(action("Sibh", after: ["hocj"])), "tên riêng hoa đầu")
  }

  func testRankingConfidenceRules() {
    func lookup(_ freq: [String: Int], phrases: Set<String> = []) -> TypoCorrector.Lookup {
      TypoCorrector.Lookup(
        frequency: { freq[$0] ?? 0 },
        containsPhrase: { phrases.contains($0.joined(separator: " ")) })
    }
    // Ứng viên duy nhất, phổ biến, nhưng là sửa phỏng đoán không có ngữ cảnh → không chắc.
    let alone = TypoCorrector.rank(
      typedVariants: [("x", .insertMark)], leftContext: [], lookup: lookup(["x": 600]))
    XCTAssertFalse(alone.isConfident)
    // Khớp bigram → chắc.
    let ctx = TypoCorrector.rank(
      typedVariants: [("x", .adjacentKey)], leftContext: ["p"], lookup: lookup(["x": 300], phrases: ["p x"]))
    XCTAssertTrue(ctx.isConfident)
    XCTAssertTrue(ctx.best?.isAutoApplicable == true)
    // Phụ âm đầu: tất định, chắc dù hiếm.
    let spell = TypoCorrector.rank(
      typedVariants: [("x", .initialSpelling)], leftContext: [], lookup: lookup(["x": 150]))
    XCTAssertTrue(spell.isConfident)
  }

  // MARK: - Tầng sâu: thiếu chữ, lỗi kép

  func testMissingLetterNeedsPhraseContext() {
    XCTAssertEqual(action("nguowf", after: ["con"]), .replace("người"), "thiếu chữ i")
    XCTAssertEqual(action("snh", after: ["hocj"]), .replace("sinh"), "thiếu chữ i")
    XCTAssertFalse(isReplace(action("nguowf")), "không ngữ cảnh: không đoán")
    XCTAssertFalse(isReplace(action("snh")), "không ngữ cảnh: không đoán")
  }

  func testRepeatPlusOneMoreError() {
    XCTAssertEqual(action("ngguoif", after: ["con"]), .replace("người"), "g lặp + quên dấu móc")
    XCTAssertFalse(isReplace(action("ngguoif")), "không ngữ cảnh: không đoán")
  }

  func testSwapAndMissingFinalApplyWhenPhraseMatches() {
    XCTAssertEqual(action("hteer", after: ["cos"]), .replace("thể"), "đảo hai phím đầu: có thể")
    XCTAssertEqual(action("laaj", after: ["ddoocj"]), .replace("lập"), "thiếu p: độc lập, không phải \"lạ\"")
  }

  func testEnglishWordFixedOnlyWhenItCompletesAVietnamesePhrase() {
    XCTAssertEqual(action("hop", after: ["cuoocj"]), .replace("họp"), "cuộc họp: hop quên dấu nặng")
    XCTAssertFalse(isReplace(action("hop")), "không ngữ cảnh: giữ chữ tiếng Anh")
    XCTAssertFalse(isReplace(action("email", after: ["cais"])))
    XCTAssertFalse(isReplace(action("code", after: ["tooi"])))
  }

  func testUserAllowedEnglishWordIsNeverPhraseFixed() {
    let snapshot = DefaultsSnapshot(.userAllowWords, .personalDictionaryEnabled)
    defer { snapshot.restore() }
    Defaults[.personalDictionaryEnabled] = true
    Defaults[.userAllowWords] = ["hop"]
    XCTAssertFalse(isReplace(action("hop", after: ["cuoocj"])), "chữ người dùng cho phép: không sửa theo cụm")
  }
}
