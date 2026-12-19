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
    // Bảng bit của `areAdjacent` khớp bảng gốc cho mọi cặp chữ (GĐ22).
    let letters = Array("abcdefghijklmnopqrstuvwxyz")
    for a in letters {
      for b in letters {
        XCTAssertEqual(QwertyNeighbors.areAdjacent(a, b), QwertyNeighbors.map[a]?.contains(b) ?? false, "\(a)\(b)")
      }
    }
    XCTAssertFalse(QwertyNeighbors.areAdjacent("A", "s"), "chỉ chữ thường")
    XCTAssertFalse(QwertyNeighbors.areAdjacent("1", "2"))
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

  /// Từ tiếng Anh (`hop`) chỉ được sửa bằng phím dấu thiếu, nên quyết định chỉ đọc bảng xếp
  /// hạng không có tầng sâu — tầng sâu không bao giờ được tính cho nó (đỡ trễ ở phím Space).
  func testEnglishWordDecisionNeverComputesTheDeepTier() {
    let engine = SpellDecisionEngine.shared
    var cfg = SpellDecisionConfig()
    cfg.autoTypoCorrection = true
    cfg.autoApplyTypoCorrection = true
    let candidate = TypoCorrector.Candidate(
      word: "họp", edit: .insertMark, context: .bigram, zipf: 4, score: 6)
    var result = TypoCorrector.Result(candidates: [candidate], isConfident: true)
    result.originalIsWord = false
    let typo = TypoContext(
      correction: { XCTFail("từ tiếng Anh không được xếp hạng tầng sâu"); return result },
      withoutDeepTier: { result })
    XCTAssertEqual(
      engine.unchangedRawTypoDecision(rawInput: "hop", config: cfg, typo: typo), .correctTypo("họp"))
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
    XCTAssertFalse(isReplace(action("nguowf")), "không ngữ cảnh: không đoán")
  }

  func testChatAbbreviationsAreNotCorrected() {
    // Bỏ / chèn một chữ cũng ra chữ thật khớp cụm, nhưng đây là viết tắt khi chat.
    for (ctx, abbr) in [("ddi", "hqua"), ("cos", "mng"), ("khoong", "tgian"), ("nhaf", "lquan"),
                        ("cos", "nma"), ("nhaf", "bnh"), ("hocj", "snh")] {
      XCTAssertFalse(isReplace(action(abbr, after: [ctx])), "\(ctx) \(abbr)")
    }
    XCTAssertTrue(KeySpaceCorrector.looksLikeAbbreviation("hteer", method: .Telex), "dạng viết tắt…")
    XCTAssertEqual(action("hteer", after: ["cos"]), .replace("thể"), "…nhưng đảo phím vẫn sửa")
    XCTAssertFalse(KeySpaceCorrector.looksLikeAbbreviation("nguowf", method: .Telex))
    XCTAssertFalse(KeySpaceCorrector.looksLikeAbbreviation("nhw", method: .Telex), "w là ư")
    XCTAssertFalse(KeySpaceCorrector.looksLikeAbbreviation("tthee", method: .Telex), "phím lặp")
    XCTAssertTrue(KeySpaceCorrector.looksLikeAbbreviation("nhw", method: .VNI))
    // Quên nguyên âm mà có phím dấu: chữ Việt gõ sót, không phải viết tắt.
    XCTAssertFalse(KeySpaceCorrector.looksLikeAbbreviation("hcj", method: .Telex))
    XCTAssertFalse(KeySpaceCorrector.looksLikeAbbreviation("th7c1", method: .VNI))
    XCTAssertEqual(action("hcj", after: ["sinh"]), .replace("học"))
    // Phím kề thừa đi sau phím định gõ: vẫn sửa dù hai phụ âm đầu sai luật.
    XCTAssertEqual(action("tgrowj", after: ["hoox"]), .replace("trợ"))
    XCTAssertEqual(action("hgai", after: ["car"]), .replace("hai"))
  }

  /// Telex: phím dấu thanh chen giữa hai phụ âm thành phụ âm đầu là gõ dấu sớm, không phải
  /// viết tắt (ca thật `pjhast` → "phát"); phím dấu đứng trước nguyên âm vẫn là chữ.
  func testEarlyToneKeyBetweenInitialConsonantsIsNotAnAbbreviation() {
    XCTAssertFalse(KeySpaceCorrector.looksLikeAbbreviation("pjhast", method: .Telex), "p·j·h = ph")
    XCTAssertFalse(KeySpaceCorrector.looksLikeAbbreviation("tjrung", method: .Telex), "t·j·r = tr")
    XCTAssertTrue(KeySpaceCorrector.looksLikeAbbreviation("tsao", method: .Telex), "tại sao: s trước nguyên âm")
    XCTAssertTrue(KeySpaceCorrector.looksLikeAbbreviation("hsqua", method: .Telex), "h·q không thành phụ âm đầu")
    XCTAssertEqual(action("pjhast", after: ["tooi"]), .replace("phát"))
  }

  func testRepeatPlusOneMoreError() {
    XCTAssertEqual(action("ngguoif", after: ["con"]), .replace("người"), "g lặp + quên dấu móc")
    XCTAssertFalse(isReplace(action("ngguoif")), "không ngữ cảnh: không đoán")
  }

  func testRepeatedKeyPlusMissingMarkPrefersThePhrase() {
    // Bỏ phím lặp ra chữ có thật nhưng lạc cụm; thêm dấu thì thành cụm: chọn bản thành cụm.
    XCTAssertEqual(action("tta", after: ["moo"]), .replace("tả"), "mô tả")
    XCTAssertEqual(action("anhh", after: ["hinhf"]), .replace("ảnh"), "hình ảnh")
    XCTAssertEqual(action("mmang", after: ["cachs"]), .replace("mạng"), "cách mạng")
    // Hai cụm cùng hợp lệ (lịch sử / lịch sự): không đoán, và không tự áp "sư" lạc cụm.
    XCTAssertNotEqual(action("ssuw", after: ["lichj"]), .replace("sư"))
    XCTAssertFalse(isReplace(action("ssuw", after: ["lichj"])))
    // Không ngữ cảnh: vẫn chỉ bỏ phím lặp.
    XCTAssertEqual(action("anhh"), .replace("anh"))
    // Dấu đã gõ thì giữ: "trở" + "mmawts" là "mắt", không đổi thành "mặt" theo cụm "trở mặt".
    XCTAssertEqual(action("mmawts", after: ["trowr"]), .replace("mắt"))
  }

  /// Nửa đầu từ láy ("thoai thoải") là âm tiết có thật dù hiếm: "dốc" + `thoai` không thành
  /// "dốc thoải" theo cụm với từ trước. Chữ không có thật vẫn được sửa như cũ.
  func testReduplicationFirstHalfIsNotCompletedByPhrase() {
    XCTAssertFalse(isReplace(action("thoai", after: ["doocs"])), "dốc thoai thoải")
    XCTAssertEqual(action("hop", after: ["cuoocj"]), .replace("họp"))
  }

  /// Sửa chính tả phụ âm đầu (`k`→`c`) không có bằng chứng ngữ cảnh nhường cho chữ thiếu `h` mà
  /// cặp âm tiết với từ trước cho thấy quen thuộc hơn ("tôi không", không phải "tôi công").
  func testPairTableOverrulesInitialSpellingFix() {
    XCTAssertEqual(action("koong", after: ["tooi"]), .replace("không"))
    XCTAssertEqual(action("koong", after: ["mej", "coo"]), .replace("không"))
    XCTAssertEqual(action("kac1", after: ["d9u7o7ng2", "cho", "ke3"], .VNI), .replace("khác"))
    // Không ngữ cảnh: vẫn sửa chính tả như cũ.
    XCTAssertEqual(action("kais"), .replace("cái"))
  }

  /// Lỗi kép (lặp phím + quên dấu): bỏ phím lặp ra chữ hiếm không bằng chứng ("noi") trong khi
  /// bản thêm dấu phổ biến hơn hẳn ("nói"): bỏ dở, không sửa một nửa. Lặp phím thuần ra chữ phổ
  /// biến vẫn sửa.
  func testRepeatedKeyHalfFixIsAbandonedWithoutContext() {
    XCTAssertNotEqual(action("noii", after: ["cungx"]), .replace("noi"))
    XCTAssertNotEqual(action("nuui", after: ["been", "kia"]), .replace("nui"))
    XCTAssertEqual(action("khoongg", after: ["cungx"]), .replace("không"))
    XCTAssertEqual(action("anhh", after: ["cuar"]), .replace("anh"))
  }

  /// Lỗi kép sửa một nửa so theo độ hợp ngữ cảnh (tần suất + cặp với từ trước): bản thêm dấu
  /// hợp hơn rõ thì bỏ dở, hợp hơn hẳn và gắn với từ trước thì sửa luôn thành bản thêm dấu.
  func testHalfFixWeighsTheMarkedWordInContext() {
    // "bà" / "lại" hợp ngữ cảnh hơn "ba" / "lai" ≥ 2 bit nhưng chưa đủ chắc: bỏ dở.
    XCTAssertFalse(isReplace(action("bba", after: ["sau", "hungf", "gawpj"])), "gặp ba / gặp bà")
    XCTAssertFalse(isReplace(action("llai", after: ["sau", "anh", "goij"])), "gọi lai / gọi lại")
    // Hơn hẳn (≥ 4 bit) và gắn với từ trước: sửa thành bản thêm dấu.
    XCTAssertEqual(action("qquaay", after: ["cos", "bieets", "ker"]), .replace("quấy"), "kẻ quấy")
    XCTAssertEqual(action("cuss", after: ["oong", "baf", "thif"]), .replace("cứ"), "thì cứ")
    // Lặp phím thuần ra chữ hợp ngữ cảnh vẫn sửa.
    XCTAssertEqual(action("khoongg", after: ["cungx"]), .replace("không"))
    XCTAssertEqual(action("ttooi", after: ["cuar"]), .replace("tôi"))
  }

  /// Sửa rẻ (bỏ phím lặp, nửa cặp dấu mũ, chính tả phụ âm đầu) cũng so với cách đọc khác của
  /// cùng phím thô — gõ trượt phím kề, gõ sót một chữ: hợp ngữ cảnh hơn rõ thì bỏ dở, hơn hẳn và
  /// gắn với từ trước thì sửa thành cách đọc đó (GĐ9).
  func testCheapFixWeighsOtherReadingsOfTheSameKeys() {
    // Phím kề: `lajj` có thể là `laij` "lại".
    XCTAssertNotEqual(action("lajj", after: ["thoaij", "cuar", "thu"]), .replace("lạ"))
    XCTAssertEqual(action("gojj", after: ["chungs", "em", "thuwowngf"]), .replace("gọi"))
    XCTAssertEqual(action("niis", after: ["coo"]), .replace("nói"))
    // Sót chữ: `cim` có thể là `chim`, `naanj` có thể là `nhaanj`.
    XCTAssertFalse(isReplace(action("cim", after: ["tinhf", "trangj", "sawn"])), "săn chim")
    XCTAssertFalse(isReplace(action("naanj", after: ["aays", "khoong", "dams"])), "dám nhận")
  }

  /// Chính tả phụ âm đầu không bằng chứng ngữ cảnh mà phím kề / chữ bị sót cho chữ hợp ngữ cảnh
  /// gần bằng hoặc hơn: bỏ dở, không sửa thành chữ chính tả lạc ngữ cảnh (GĐ12, ca câu thật).
  func testInitialSpellingYieldsToAnAdjacentKeyOrMissingLetterReading() {
    XCTAssertFalse(isReplace(action("kaf", after: ["cuar", "ddiaj", "ddaoj"])), "địa đạo là, không phải cà")
    XCTAssertFalse(isReplace(action("kam2", after: ["may2", "sang", "d9a6y"], .VNI)), "sang đây làm, không phải càm")
    XCTAssertFalse(isReplace(action("kux", after: ["ddoongf", "baof", "bij"])), "bị lũ, không phải cũ")
    XCTAssertFalse(isReplace(action("kachs", after: ["thieeus"])), "thiếu khách, không phải cách")
    // Không có cách đọc nào khác gần bằng: vẫn sửa chính tả như cũ.
    XCTAssertEqual(action("kais"), .replace("cái"))
    XCTAssertEqual(action("koong", after: ["tooi"]), .replace("không"))
  }

  /// Bản thêm dấu đã thắng sửa một nửa thì không bị đối thủ không bằng chứng mà kém hợp ngữ cảnh
  /// hơn ≥ 2 bit chặn (`noii` → "nói", không phải "nơi"); phím thô 3 phím vẫn không đủ chắc.
  func testDominantMarkedWordOverrulesWeakRivals() {
    XCTAssertEqual(action("noii", after: ["suwj", "hungf", "cungx"]), .replace("nói"))
  }

  /// Đầu câu (không ngữ cảnh trái): bỏ phím lặp ra chữ hiếm trong khi bản thêm dấu phổ biến hơn
  /// hẳn thì bỏ dở, chờ từ sau sửa ngược; bỏ phím lặp ra chữ phổ biến vẫn sửa.
  func testHalfFixWithoutLeftContextIsAbandoned() {
    XCTAssertFalse(isReplace(action("ongg")), "ong / ông")
    XCTAssertEqual(action("anhh"), .replace("anh"))
    XCTAssertEqual(action("khoongg"), .replace("không"))
  }

  /// Sửa phỏng đoán có bằng chứng ngữ cảnh mà các đối thủ đều là sửa phỏng đoán không bằng
  /// chứng: cách biệt nới còn `evidenceConfidenceMargin`. Chữ gõ đúng mà hiếm thì không đụng.
  func testEvidencedGuessNeedsASmallerMargin() {
    XCTAssertEqual(action("teho", after: ["tieeps", "tucj"]), .replace("theo"))
    XCTAssertEqual(action("bwts", after: ["rooif", "oong"]), .replace("bắt"))
    XCTAssertFalse(isReplace(action("vanh", after: ["ddocj"])), "đọc vanh vách")
    XCTAssertFalse(isReplace(action("cco", after: ["banj"])), "3 phím: có / cô / cho, không đoán")
  }

  /// Sửa phỏng đoán không có bằng chứng ngữ cảnh mà không có đối thủ trong cả ba tầng: tự áp
  /// sau ngữ cảnh tiếng Việt (`TypoCorrector.markingUncontested`); đầu câu thì chờ từ sau.
  func testUncontestedGuessIsApplied() {
    XCTAssertEqual(action("nooikj", after: ["nhaapj", "laauj", "hay"]), .replace("nội"), "thừa phím k")
    XCTAssertEqual(action("quewe", after: ["oong"]), .replace("quê"), "thừa phím w")
    XCTAssertEqual(action("labgf", after: ["bij", "dduwa", "ddeens"]), .replace("làng"), "phím kề")
    XCTAssertEqual(
      action("l7p1", after: ["gio73", "danh", "sach1"], .VNI), .replace("lớp"), "VNI sót nguyên âm, có phím số")
    XCTAssertEqual(action("khac", after: ["cho", "hungf", "thaays"]), .replace("khác"), "không phải \"kha\"")
    XCTAssertFalse(isReplace(action("lol", after: ["tooi", "dduwngf"])), "3 phím, chữ sửa không dấu")
    XCTAssertFalse(isReplace(action("nooikj")), "đầu câu: chờ từ sau")
    XCTAssertFalse(isReplace(action("suhwowngs", after: ["thaays"])), "9 phím: tầng sâu không chèn chữ, không chắc hết đối thủ")
    XCTAssertFalse(isReplace(action("Nooikj", after: ["nhaapj", "laauj", "hay"])), "hoa đầu do người gõ")
  }

  /// Gõ dấu xong ngón trượt chạm thêm phím kề (`KeySpaceCorrector.Edit.dropAdjacentExtra`): sửa
  /// không đối thủ chỉ cần cách biệt `uncontestedInsertGap` (1,0; 0,75 từ GĐ20) thay vì 1,5 của bỏ phím bất kỳ.
  /// Ca lấy từ bộ đo câu thật (loại `extraMark`), 6.9 để nguyên.
  func testSlipAfterMarkKeyIsAppliedWithASmallerGap() {
    XCTAssertEqual(action("lamfg", after: ["ddua", "nhau"]), .replace("làm"), "f rồi trượt sang g")
    XCTAssertEqual(action("phaird", after: ["mayf"]), .replace("phải"), "r rồi trượt sang d")
    XCTAssertEqual(action("buooire", after: ["anh", "chowf", "car"]), .replace("buổi"), "r rồi trượt sang e")
    XCTAssertFalse(isReplace(action("lamfg")), "đầu câu: chờ từ sau")
    // Sau `w` (dấu móc) thì không: `suwqr` là `a` trượt sang `q` ("sửa"), bỏ `q` ra "sử" là sai.
    XCTAssertNotEqual(action("suwqr", after: ["banj"]), .replace("sử"), "không bỏ phím kề sau w")
  }

  /// Phím thừa kề phím chữ ngay trước (`dropNeighborExtra`, GĐ22): sửa không đối thủ sau ngữ cảnh
  /// tiếng Việt với cách biệt `uncontestedNeighborExtraGap`; phím thô thành dạng viết tắt chỉ vì
  /// phím thứ hai gõ trượt (`lkusc`, `nmos`) vẫn được sửa, viết tắt "chữ đầu + cả từ" thì không
  /// (`gvien` "giáo viên"). Ca từ sổ lỗi gõ thật.
  func testNeighborSlipIsAppliedAfterVietnameseContext() {
    XCTAssertEqual(action("xinm", after: ["tooi"]), .replace("xin"))
    XCTAssertEqual(action("luisc", after: ["tooi"]), .replace("lúc"))
    XCTAssertEqual(action("lkusc", after: ["tooi"]), .replace("lúc"))
    XCTAssertEqual(action("nmos", after: ["tooi"]), .replace("nó"))
    XCTAssertFalse(isReplace(action("xinm")), "đầu câu: chờ từ sau")
    XCTAssertFalse(isReplace(action("gvien", after: ["lamf"])), "viết tắt giáo viên")
    XCTAssertFalse(isReplace(action("mng", after: ["tooi"])), "viết tắt mọi người")
    XCTAssertTrue(KeySpaceCorrector.isAbbreviationOnlyByNeighborSlip("lkusc", method: .Telex))
    XCTAssertTrue(KeySpaceCorrector.isAbbreviationOnlyByNeighborSlip("nmos", method: .Telex))
    XCTAssertFalse(KeySpaceCorrector.isAbbreviationOnlyByNeighborSlip("mng", method: .Telex))
    XCTAssertFalse(KeySpaceCorrector.isAbbreviationOnlyByNeighborSlip("hqua", method: .Telex), "h, q không kề")
  }

  /// Phụ âm đầu có chữ gõ lặp (tiếng Việt không có phụ âm đầu đôi); Telex `dd` là "đ", không tính.
  func testDoubledInitialConsonant() {
    func t(_ raw: String, _ method: TypingMethods = .Telex) -> Bool {
      KeySpaceCorrector.hasDoubledInitialConsonant(raw, method: method)
    }
    XCTAssertTrue(t("ccas"))
    XCTAssertTrue(t("llai"))
    XCTAssertTrue(t("khhac"))
    XCTAssertTrue(t("trren"))
    XCTAssertTrue(t("ngguoif"))
    XCTAssertTrue(t("TTOI"))
    XCTAssertTrue(t("rra6t", .VNI))
    XCTAssertTrue(t("dda4", .VNI), "VNI gõ đ bằng d9: dd là gõ lặp")
    XCTAssertFalse(t("ddi"), "Telex dd = đ")
    XCTAssertFalse(t("dddi"), "Telex ddd = dd trơn")
    XCTAssertFalse(t("anhh"), "lặp ở âm cuối")
    XCTAssertFalse(t("tieengs"))
    XCTAssertFalse(t("kkm"), "không có nguyên âm")
    XCTAssertFalse(t("mm"))
  }

  /// Lỗi kép lặp phím ở phụ âm đầu (GĐ10): phím lặp chắc chắn là lỗi, nên bản thêm dấu được nâng
  /// khi hơn bản sửa một nửa ≥ 3 bit và hơn mọi đối thủ khác ≥ 3 bit, không cần gắn với từ trước;
  /// bỏ phím lặp ra chữ không có thật thì lỗi kép chỉ thêm dấu được tự áp khi không có đối thủ.
  func testDoubledInitialConsonantTrustsTheMarkedWord() {
    XCTAssertEqual(action("ttre", after: ["neeus", "mux"]), .replace("trẻ"))
    XCTAssertEqual(action("tthong", after: ["rangf", "ngayf", "hooij"]), .replace("thông"))
    XCTAssertEqual(action("khhach", after: ["thieeus"]), .replace("khách"), "khach không phải chữ")
    XCTAssertEqual(action("rra6t", after: ["o6ng"], .VNI), .replace("rất"))
    // Đối thủ sát nút ("nói" / "nơi"): vẫn bỏ dở.
    XCTAssertFalse(isReplace(action("nnoi", after: ["oong", "truwowngr", "thoon"])), "nói / nơi")
    // Bản sửa một nửa là chữ rất phổ biến ("máy", "ma"): có thể chỉ là gõ lặp thuần, không nâng.
    XCTAssertNotEqual(action("mmays", after: ["ddem"]), .replace("mấy"))
    XCTAssertNotEqual(action("mma", after: ["cootj"]), .replace("mà"))
    // Bước thứ hai đổi chữ cái (phím kề) thì không tự áp như sửa không đối thủ.
    XCTAssertNotEqual(action("nggy", after: ["dduwowcj", "dduwa"]), .replace("ngu"))
    // Lặp phím thuần ở phụ âm đầu vẫn sửa như cũ; Telex `ddd` không thuộc luật này.
    XCTAssertEqual(action("kkhoong", after: ["cungx"]), .replace("không"))
  }

  /// Bỏ nửa cặp dấu mũ ra chữ hiếm ("thá") trong khi chèn chữ bị sót ra chữ phổ biến hơn hẳn
  /// ("thấy"): bỏ dở.
  func testDoubledMarkHalfFixIsAbandonedWhenAMissingLetterIsLikelier() {
    XCTAssertNotEqual(action("thaas", after: ["thoong", "howi", "khi"]), .replace("thá"))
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
