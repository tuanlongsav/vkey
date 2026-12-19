import Defaults
import XCTest

@testable import VKeyCore
@testable import vkey

/// Tự sửa gõ thừa / lặp phím + ngữ cảnh 2–3 từ (`TypoCorrector`, nhánh `.correctTypo`).
final class TypoCorrectorTests: SpellResetTestCase {
  private var statsSnapshot: DefaultsSnapshot?

  override func setUp() {
    super.setUp()
    Defaults.reset(.autoTypoCorrection)
    // Tín hiệu cá nhân lấy từ thống kê thật của máy: tắt để test tất định.
    statsSnapshot = DefaultsSnapshot(.statisticsEnabled, .typoCorrectionExceptions)
    Defaults[.statisticsEnabled] = false
    Defaults[.typoCorrectionExceptions] = []
  }

  override func tearDown() {
    statsSnapshot?.restore()
    super.tearDown()
  }

  // MARK: - Helpers

  private func typed(_ keys: String, _ method: TypingMethods = .Telex, into p: InputProcessor? = nil) -> InputProcessor {
    let p = p ?? InputProcessor(method: method)
    p.newWord(keepContext: true)
    for c in keys { p.push(char: c) }
    return p
  }

  private func action(_ keys: String, _ method: TypingMethods = .Telex) -> CommitAction {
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

  /// Gõ theo tiền tố (`PrefixTyper`) cho đúng chữ như gõ lại từ đầu, với mọi biến thể của ba
  /// tầng; `liveBuffer` chỉ bỏ biến thể khi engine đã dừng xử lý.
  func testPrefixTyperMatchesFreshTyping() {
    var env = TypingEnvironment.current
    env.unknownSyllablePolicy = .restoreRaw
    let cases: [(TypingMethods, String)] = [
      (.Telex, "nguowif"), (.Telex, "ddoongf"), (.Telex, "thhanhf"), (.Telex, "TIEENGS"),
      (.Telex, "hello"), (.VNI, "d9o6ng2"), (.VNI, "nguo72i"),
    ]
    for (method, raw) in cases {
      let chars = Array(raw)
      let typer = KeySpaceCorrector.PrefixTyper(chars, method: method, env: env)
      XCTAssertEqual(typer.original, KeySpaceCorrector.typed(chars, method: method, env: env), raw)
      let all = KeySpaceCorrector.variants(
        of: chars, markKeys: KeySpaceCorrector.markKeys(for: method),
        doubledMarks: KeySpaceCorrector.doubledMarkLetters(for: method))
        + KeySpaceCorrector.extendedVariants(of: chars, method: method)
        + KeySpaceCorrector.deepVariants(of: chars, method: method)
      XCTAssertGreaterThan(all.count, 20, raw)
      for v in all {
        let fresh = KeySpaceCorrector.typed(v.keys, method: method, env: env)
        XCTAssertEqual(typer.typed(v.keys), fresh, "\(raw) → \(String(v.keys))")
        if let live = typer.liveBuffer(v.keys) {
          XCTAssertEqual(KeySpaceCorrector.PrefixTyper.nfc(live.transformed), fresh)
        } else {
          var b = WordBuffer()
          b.newWord()
          var stopped = false
          for c in v.keys {
            b.push(char: c, engine: method.makeEngine(), env: env)
            if b.stopProcessing, !b.stoppedByEnglishWord { stopped = true }
          }
          XCTAssertTrue(stopped, "\(raw) → \(String(v.keys)): bỏ dở mà engine chưa từng dừng")
        }
      }
    }
  }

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

  /// Phím dấu thanh gõ đúp ở cuối là cách thoát dấu để giữ chữ cái: bỏ phím đúp ra một chữ hiếm,
  /// không bằng chứng ngữ cảnh thì giữ chữ đã thoát dấu (`poss` → "pos", không phải "pó";
  /// `passs` không thành "pá"); chữ phổ biến vẫn được sửa (`lamff` → "làm"). GĐ10, dữ liệu thật.
  func testRareToneEscapeIsKept() {
    XCTAssertEqual(action("poss"), .none)
    XCTAssertEqual(action("passs"), .none)
    XCTAssertEqual(action("yess"), .none)
    XCTAssertEqual(action("nass"), .none, "GĐ22: \"ná\" Zipf 3,46 < 3,5, máy \"nas\"")
    XCTAssertEqual(action("lamff"), .replace("làm"))
    XCTAssertEqual(action("vieetjj"), .replace("việt"))
    let p = InputProcessor(method: .Telex)
    p.newWord()
    commitWords(["mays"], p)
    XCTAssertEqual(typed("poss", into: p).pendingCommitAction()?.action ?? .none, .none)
    XCTAssertEqual(typed("lamff", into: p).pendingCommitAction()?.action ?? .none, .replace("làm"))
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
    for keys in ["coong3", "d9u7o7ng2"] {
      if case .replace(let w) = action(keys, .VNI) { XCTFail("'\(keys)' đã là âm tiết thật nhưng bị sửa thành '\(w)'") }
    }
  }

  func testDoesNotTouchCamelCaseOrDigitsOrProperNouns() {
    XCTAssertFalse(CommitPolicy.isTypoCorrectionShape("khoOngg", method: .Telex))
    XCTAssertFalse(CommitPolicy.isTypoCorrectionShape("khoongg2", method: .Telex))
    XCTAssertTrue(CommitPolicy.isTypoCorrectionShape("khong6g", method: .VNI))
    XCTAssertTrue(CommitPolicy.isTypoCorrectionShape("KHOONGG", method: .Telex))
    XCTAssertFalse(CommitPolicy.isTypoCorrectionShape("kh", method: .Telex))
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
    // 6.0: `suggestionEnabled` không còn là cổng (5.3 đã gom về "Khi xuống từ"; khoá
    // Defaults chỉ còn cho `StartupMigrations.foldSuggestionToggle` + sao lưu cũ).
  }

  // MARK: - Ngữ cảnh bên trái

  func testContextPicksCompoundWord() {
    // Không ngữ cảnh: "quaaan" (thừa một `a`) mơ hồ giữa "quân" / "quan" → không tự thay.
    let alone = TypoCorrector.rank(
      keys: "quaaan", method: .Telex, env: .current, leftContext: [], lookup: .current)
    XCTAssertEqual(Set(alone.words.prefix(2)), ["quân", "quan"])
    XCTAssertFalse(alone.isConfident)
    if case .replace(let w) = action("quaaan") { XCTFail("không ngữ cảnh mà vẫn thay thành '\(w)'") }

    let p = InputProcessor(method: .Telex)
    p.newWord()
    commitWords(["khoong"], p)
    XCTAssertEqual(p.leftContext.words, ["không"])
    _ = typed("quaaan", into: p)
    XCTAssertEqual(p.pendingCommitAction()?.action, .replace("quân"), "không quân")

    // "hải quân" và "hải quan" đều là từ ghép → ngữ cảnh không phân định được → không đoán.
    let both = InputProcessor(method: .Telex)
    both.newWord()
    commitWords(["hari"], both)
    _ = typed("quaaan", into: both)
    if case .replace(let w) = both.pendingCommitAction()?.action { XCTFail("hải + quaaan bị đoán thành '\(w)'") }

    // "cơ quan" → quan.
    let co = InputProcessor(method: .Telex)
    co.newWord()
    commitWords(["cow"], co)
    _ = typed("quaaan", into: co)
    XCTAssertEqual(co.pendingCommitAction()?.action, .replace("quan"), "cơ quan")
  }

  func testOneExtraKeyBeatsSwapWithoutContext() {
    // `cuwwar`: thừa một `w` → "cửa"; "của" cần đảo phím nên xếp sau.
    XCTAssertEqual(action("cuwwar"), .replace("cửa"))
  }

  func testContextKeepsLastTwoAndResetsAtBoundaries() {
    let p = InputProcessor(method: .Telex)
    p.newWord()
    // Giữ 3 từ cuối (đủ cho cụm 4 âm tiết).
    commitWords(["ban", "tooi", "ddi", "hocj"], p)
    XCTAssertEqual(p.leftContext.words, ["tôi", "đi", "học"])

    for c in "nhaf" { p.push(char: c) }
    pressKey(p, Self.periodKey)
    XCTAssertEqual(p.leftContext.words, [], "dấu câu cắt ngữ cảnh")

    commitWords(["tooi"], p)
    XCTAssertEqual(p.leftContext.words, ["tôi"])
    p.newWord()  // như click chuột / đổi app
    XCTAssertEqual(p.leftContext.words, [])

    commitWords(["hello"], p)
    XCTAssertEqual(p.leftContext.words, [], "từ không thuộc từ điển tự sửa cắt ngữ cảnh")
  }

  // MARK: - Xếp hạng thuần (từ điển giả)

  private func lookup(
    freq: [String: Int], phrases: Set<String> = [], personal: PersonalUsage = .empty,
    bigrams: BigramTable = .empty
  ) -> TypoCorrector.Lookup {
    TypoCorrector.Lookup(
      frequency: { freq[$0] ?? 0 },
      containsPhrase: { phrases.contains($0.joined(separator: " ")) },
      personal: personal,
      bigrams: { bigrams })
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

    // Gần hoà (cách 0,9 < ngưỡng 1): tần suất cá nhân cộng thêm cũng không làm thành chắc chắn.
    let near = TypoCorrector.rank(
      typedVariants: variants, leftContext: [],
      lookup: lookup(freq: ["x": 500, "y": 650], personal: PersonalUsage(words: ["y": 10_000])))
    XCTAssertEqual(near.best?.word, "y")
    XCTAssertFalse(near.isConfident)
  }

  /// Cụm người dùng hay gõ (≥ `personalEvidenceMinCount` lần) là bằng chứng ngữ cảnh cho sửa
  /// phỏng đoán (`Candidate.personalCollocation`) dù từ điển cụm không có: chèn phím dấu / phím kề
  /// (`requiresContext`) được chắc chắn. Dưới ngưỡng, hay không có thói quen, như cũ.
  func testPersonalPhraseAtThresholdIsContextEvidenceForGuessEdits() {
    let variants: [(word: String, edit: KeySpaceCorrector.Edit)] = [("y", .insertMark), ("z", .adjacentKey)]
    let freq = ["y": 300, "z": 300]
    let n = TypoCorrector.personalEvidenceMinCount
    func ranked(_ count: Int) -> TypoCorrector.Result {
      TypoCorrector.rank(
        typedVariants: variants, leftContext: ["p"],
        lookup: lookup(freq: freq, personal: PersonalUsage(phrases: count > 0 ? ["p y": count] : [:])))
    }
    let none = ranked(0)
    XCTAssertFalse(none.best?.hasContextEvidence ?? true)
    XCTAssertFalse(none.isConfident, "sửa phỏng đoán không bằng chứng: không chắc")

    let below = ranked(n - 1)
    XCTAssertEqual(below.best?.word, "y")
    XCTAssertFalse(below.best?.personalCollocation ?? true, "dưới ngưỡng: chỉ đổi thứ tự / cộng điểm")
    XCTAssertFalse(below.isConfident)

    let habitual = ranked(n)
    XCTAssertEqual(habitual.best?.word, "y")
    XCTAssertEqual(habitual.best?.context, .personalPhrase, "không phải khớp cụm từ điển")
    XCTAssertTrue(habitual.best?.personalCollocation ?? false)
    XCTAssertTrue(habitual.best?.hasContextEvidence ?? false)
    XCTAssertTrue(habitual.best?.isAutoApplicable ?? false)
    XCTAssertTrue(habitual.isConfident, "cụm quen + cách biệt đủ → chắc")

    // Sửa ngược (có từ sau): thói quen không dựng bằng chứng.
    let retro = TypoCorrector.rank(
      typedVariants: variants, leftContext: ["p"], rightContext: "q",
      lookup: lookup(freq: freq, personal: PersonalUsage(phrases: ["p y": 100, "y q": 100])))
    XCTAssertFalse(retro.candidates.contains(where: \.personalCollocation))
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

  /// Bỏ phím kề QWERTY của phím dấu ngay trước nó là gõ trượt ngón (`dropAdjacentExtra`); phím kề
  /// của một chữ cái, hay phím dấu chưa có nguyên âm trước (phụ âm đầu `s`, `r`, `x`), vẫn là `dropKey`.
  func testSlipAfterMarkKeyClassification() {
    func edits(_ keys: String, _ method: TypingMethods = .Telex) -> [String: KeySpaceCorrector.Edit] {
      Dictionary(
        KeySpaceCorrector.variants(
          of: Array(keys), markKeys: KeySpaceCorrector.markKeys(for: method),
          doubledMarks: KeySpaceCorrector.doubledMarkLetters(for: method)
        ).map { (String($0.keys), $0.edit) },
        uniquingKeysWith: { min($0, $1) })
    }
    XCTAssertEqual(edits("donjk")["donj"], .dropAdjacentExtra)
    XCTAssertEqual(edits("thowifg")["thowif"], .dropAdjacentExtra)
    XCTAssertEqual(edits("luownjhg")["luownjg"], .dropAdjacentExtra, "dấu thanh trước phụ âm cuối")
    XCTAssertEqual(edits("ddienejk")["ddienej"], .dropAdjacentExtra)
    XCTAssertEqual(edits("vafop")["vafo"], .dropNeighborExtra, "p kề chữ o ngay trước (GĐ22)")
    XCTAssertEqual(edits("vafxp")["vafx"], .dropKey, "p không kề x")
    XCTAssertEqual(edits("sdau")["dau"], .dropKey, "s là phụ âm đầu")
    XCTAssertEqual(edits("donjj")["donj"], .dropDuplicate, "lặp phím vẫn là lặp")
    let slip = KeySpaceCorrector.Edit.dropAdjacentExtra
    XCTAssertTrue(slip.isGuessEdit)
    XCTAssertFalse(slip.requiresContext)
    XCTAssertFalse(slip.isSafeWithoutContext)
    XCTAssertTrue(slip < .dropKey)
  }

  /// Phím thừa kề phím chữ ngay TRƯỚC nó (`dropNeighborExtra`, GĐ22, sổ lỗi gõ thật): `xinm`,
  /// `lkusc`, `luisc`; phím dấu chỉ tính khi chưa có nguyên âm nào trước (`thjam`); phím dấu sau
  /// nguyên âm, phím lặp, phím đầu và phím không kề vẫn như cũ.
  func testNeighborSlipClassification() {
    func edits(_ keys: String) -> [String: KeySpaceCorrector.Edit] {
      Dictionary(
        KeySpaceCorrector.variants(
          of: Array(keys), markKeys: KeySpaceCorrector.markKeys(for: .Telex),
          doubledMarks: KeySpaceCorrector.doubledMarkLetters(for: .Telex)
        ).map { (String($0.keys), $0.edit) },
        uniquingKeysWith: { min($0, $1) })
    }
    XCTAssertEqual(edits("xinm")["xin"], .dropNeighborExtra, "m kề n")
    XCTAssertEqual(edits("lkusc")["lusc"], .dropNeighborExtra, "k kề l")
    XCTAssertEqual(edits("luisc")["lusc"], .dropNeighborExtra, "i kề u")
    XCTAssertEqual(edits("thjam")["tham"], .dropNeighborExtra, "j trước mọi nguyên âm, kề h")
    XCTAssertEqual(edits("cuas")["cua"], .dropKey, "s là phím dấu sau nguyên âm")
    XCTAssertEqual(edits("donjk")["donj"], .dropAdjacentExtra, "kề phím dấu: luật GĐ10")
    XCTAssertEqual(edits("nxin")["xin"], .dropKey, "phím đầu")
    XCTAssertEqual(edits("xinn")["xin"], .dropDuplicate)
    let slip = KeySpaceCorrector.Edit.dropNeighborExtra
    XCTAssertTrue(slip.isGuessEdit)
    XCTAssertFalse(slip.requiresContext)
    XCTAssertFalse(slip.isSafeWithoutContext)
    XCTAssertEqual(TypoCorrector.editWeight(slip), TypoCorrector.editWeight(.dropKey))
  }

  /// Sửa không đối thủ: gõ trượt sau phím dấu cần cách biệt `uncontestedInsertGap`, bỏ phím bất kỳ
  /// cần `uncontestedGuessGap`.
  func testSlipAfterMarkKeyUsesTheInsertGap() {
    let lookup = TypoCorrector.Lookup(
      frequency: { ["dọn": 400, "dọ": 200][$0] ?? 0 }, containsPhrase: { _ in false })
    func ranked(_ edit: KeySpaceCorrector.Edit) -> TypoCorrector.Result {
      TypoCorrector.rank(
        typedVariants: [("dọn", edit), ("dọ", .dropKey)], leftContext: ["thu"], lookup: lookup)
    }
    // Cách biệt 0,6 × (4 − 2) = 1,2: đủ 1,0, chưa đủ 1,5.
    XCTAssertEqual(TypoCorrector.markingUncontested(ranked(.dropAdjacentExtra))?.best?.word, "dọn")
    XCTAssertNil(TypoCorrector.markingUncontested(ranked(.dropKey)))
  }

  /// Bỏ một nửa cặp phím dấu mũ Telex (`aa ee oo dd`) đổi nghĩa chữ ("laaj" → "lạ" chứ không phải
  /// "lập"), nên không được tính là bỏ phím lặp tất định.
  func testDoubledMarkDropIsNotADeterministicRepeat() {
    func edits(_ keys: String, _ method: TypingMethods = .Telex) -> [String: KeySpaceCorrector.Edit] {
      Dictionary(
        KeySpaceCorrector.variants(
          of: Array(keys), markKeys: KeySpaceCorrector.markKeys(for: method),
          doubledMarks: KeySpaceCorrector.doubledMarkLetters(for: method)
        ).map { (String($0.keys), $0.edit) },
        uniquingKeysWith: { min($0, $1) })
    }
    XCTAssertEqual(edits("laaj")["laj"], .dropDoubledMark)
    XCTAssertEqual(edits("ddeens")["deens"], .dropDoubledMark)
    XCTAssertEqual(edits("khoongg")["khongg"], .dropDoubledMark)
    XCTAssertEqual(edits("khoongg")["khoong"], .dropDuplicate, "g không phải phím dấu mũ")
    XCTAssertEqual(edits("sooongs")["soongs"], .dropDuplicate, "chuỗi ba: bỏ một vẫn còn cặp")
    XCTAssertEqual(edits("khong6g", .VNI)["khong6"], .dropDuplicate, "VNI không có cặp dấu mũ")
    XCTAssertTrue(KeySpaceCorrector.Edit.dropDoubledMark.isSafeWithoutContext)
    XCTAssertFalse(KeySpaceCorrector.Edit.dropDoubledMark.isDeterministic)
  }

  /// Bản bỏ phím lặp không thành cụm chỉ là nửa đầu của bản thêm dấu khớp cụm: không chặn biên.
  func testDominatedRepeatedKeyBase() {
    func c(_ w: String, _ e: KeySpaceCorrector.Edit, _ ctx: TypoCorrector.ContextMatch, opens: Bool = false)
      -> TypoCorrector.Candidate
    {
      TypoCorrector.Candidate(word: w, edit: e, context: ctx, zipf: 5, score: 3, opensPhrase: opens)
    }
    let su = c("sử", .repeatPlus, .bigram)
    XCTAssertTrue(TypoCorrector.isDominatedBase(c("sư", .dropDuplicate, .none), by: su))
    XCTAssertTrue(TypoCorrector.isDominatedBase(c("ta", .dropDuplicate, .none), by: c("tả", .repeatPlus, .bigram)))
    XCTAssertTrue(TypoCorrector.isDominatedBase(c("mang", .dropDuplicate, .none), by: c("mạng", .adjacentKey, .bigram)))
    XCTAssertTrue(TypoCorrector.isDominatedBase(c("la", .dropDoubledMark, .none), by: c("lá", .repeatPlus, .bigram)))
    // Đổi dấu người gõ đã gõ, bỏ dấu, hay đổi chữ: không phải "thêm dấu".
    XCTAssertFalse(TypoCorrector.isDominatedBase(c("mắt", .dropDuplicate, .none), by: c("mặt", .repeatPlus, .bigram)))
    XCTAssertFalse(TypoCorrector.isDominatedBase(c("lực", .dropDuplicate, .none), by: c("lục", .repeatPlus, .bigram)))
    XCTAssertFalse(TypoCorrector.isDominatedBase(c("ban", .dropDuplicate, .none), by: c("bàn", .repeatPlus, .none)))
    XCTAssertFalse(TypoCorrector.isDominatedBase(c("tin", .dropDuplicate, .none), by: c("tình", .repeatPlus, .bigram)))
    // Bản gốc tự nó thành cụm / mở cụm, hay không phải sửa lặp phím: là đối thủ thật.
    XCTAssertFalse(TypoCorrector.isDominatedBase(c("sư", .dropDuplicate, .bigram), by: su))
    XCTAssertFalse(TypoCorrector.isDominatedBase(c("sư", .dropDuplicate, .none, opens: true), by: su))
    XCTAssertFalse(TypoCorrector.isDominatedBase(c("sư", .dropKey, .none), by: su))
  }

  /// Tầng sâu: chèn một chữ bị bỏ sót, và lỗi kép "lặp phím + quên dấu / phím kề".
  func testDeepVariants() {
    func deep(_ keys: String, _ method: TypingMethods = .Telex) -> [String: KeySpaceCorrector.Edit] {
      Dictionary(
        KeySpaceCorrector.deepVariants(of: Array(keys), method: method, includeAdjacentKey: true)
          .map { (String($0.keys), $0.edit) },
        uniquingKeysWith: { a, _ in a })
    }
    let nguowf = deep("nguowf")
    XCTAssertEqual(nguowf["nguowif"], .insertKey, "thiếu chữ i")
    XCTAssertNil(nguowf["nguowf"], "không gồm chính chuỗi gốc")
    XCTAssertEqual(deep("hhi")["hai"], .repeatInsert, "gõ lặp h + sót a")
    XCTAssertEqual(deep("rongg")["trong"], .repeatInsert, "gõ lặp g + sót t")
    XCTAssertNil(deep("nghieengxx")["nghieeng"], "bản bỏ phím lặp dài hơn maxRepeatInsertBaseKeys: không chèn")
    XCTAssertNil(nguowf["nnguowf"], "không chèn chữ trùng chữ bên cạnh")
    XCTAssertEqual(deep("ngguoif")["nguowif"], .repeatPlus, "bỏ g lặp rồi thêm dấu móc")
    XCTAssertEqual(deep("snh")["sinh"], .insertKey)
    for edit in [KeySpaceCorrector.Edit.insertKey, .repeatPlus] {
      XCTAssertTrue(edit.requiresContext, "\(edit) chỉ tự áp khi khớp cụm")
      XCTAssertFalse(edit.isSafeWithoutContext)
    }
  }

  // MARK: - Cặp âm tiết (bigram Wikipedia)

  /// 0 tôi, 1 không, 2 khong, 3 bóng, 4 bông, 5 đá. "tôi không" chiếm 7% lần xuất hiện của "tôi"
  /// (PMI ≈ 2,8 bit, dưới mức sàn cộng điểm); "bóng đá" PMI ≈ 8,6; "bông đá" vắng dù kỳ vọng 50.
  private static let pairTable: BigramTable = {
    let data = BigramTableTests.makeTable(
      vocabulary: ["tôi", "không", "khong", "bóng", "bông", "đá"],
      unigram: [100_000, 1_000_000, 1_000, 50_000, 50_000, 100_000],
      pairs: [(0, 1, 7_000), (3, 5, 20_000)],
      totalTokens: 100_000_000, minCount: 5)
    return BigramTable(data: data)!
  }()

  /// Bảng rỗng (thiếu tệp) cho đúng kết quả như khi chưa có bigram.
  func testEmptyBigramTableChangesNothing() {
    let variants: [(word: String, edit: KeySpaceCorrector.Edit)] = [("khong", .dropDuplicate), ("không", .repeatPlus)]
    let freq = ["khong": 300, "không": 700]
    let plain = TypoCorrector.rank(typedVariants: variants, leftContext: ["tôi"], lookup: lookup(freq: freq))
    let empty = TypoCorrector.rank(
      typedVariants: variants, leftContext: ["tôi"], lookup: lookup(freq: freq, bigrams: .empty))
    XCTAssertEqual(plain, empty)
    XCTAssertFalse(plain.isConfident, "sửa kép cần bằng chứng ngữ cảnh")
  }

  /// Kết hợp quen trên Wikipedia ("tôi không", 7% sau "tôi") là bằng chứng ngữ cảnh cho sửa kép,
  /// và làm bản bỏ phím lặp không dấu ("khong") thành nửa đầu bị lấn át — kể cả khi bản đó
  /// nhiều điểm hơn (`promoting`). PMI dưới mức sàn thì không cộng điểm.
  func testCorpusCollocationIsContextEvidence() {
    let variants: [(word: String, edit: KeySpaceCorrector.Edit)] = [("khong", .dropDuplicate), ("không", .repeatPlus)]
    let freq = ["khong": 300, "không": 700]
    let r = TypoCorrector.rank(
      typedVariants: variants, leftContext: ["tôi"], lookup: lookup(freq: freq, bigrams: Self.pairTable))
    XCTAssertEqual(r.best?.word, "không")
    XCTAssertEqual(r.best?.corpusCollocation, true)
    XCTAssertEqual(r.best?.context, TypoCorrector.ContextMatch.none, "không phải cụm từ điển")
    XCTAssertTrue(r.isConfident)
    let plain = TypoCorrector.rank(typedVariants: variants, leftContext: ["tôi"], lookup: lookup(freq: freq))
    XCTAssertEqual(r.best?.score, plain.best?.score, "PMI 2,8 bit dưới mức sàn: không cộng điểm")

    // Bản bỏ phím lặp đứng đầu: đưa ứng viên có bằng chứng lên, độ chắc chắn tính lại.
    let high = TypoCorrector.rank(
      typedVariants: variants, leftContext: ["tôi"],
      lookup: lookup(freq: ["khong": 600, "không": 700], bigrams: Self.pairTable))
    XCTAssertEqual(high.best?.word, "khong", "theo điểm, bản bỏ phím lặp đứng đầu")
    let khong = high.candidates[0], khongDau = high.candidates[1]
    XCTAssertTrue(TypoCorrector.isDominatedBase(khong, by: khongDau))
    let promoted = TypoCorrector.promoting(khongDau, in: high)
    XCTAssertEqual(promoted.words, ["không", "khong"])
    XCTAssertTrue(promoted.isConfident)

    // Không có từ trước, hay sửa ngược (từ sau): không tính kết hợp quen.
    let noLeft = TypoCorrector.rank(
      typedVariants: variants, leftContext: [], lookup: lookup(freq: freq, bigrams: Self.pairTable))
    XCTAssertEqual(noLeft.candidates.contains { $0.corpusCollocation }, false)
    let retro = TypoCorrector.rank(
      typedVariants: variants, leftContext: ["tôi"], rightContext: "đá",
      lookup: lookup(freq: freq, bigrams: Self.pairTable))
    XCTAssertEqual(retro.candidates.contains { $0.corpusCollocation }, false, "sửa ngược: không")
  }

  /// Hai ứng viên cùng khớp cụm: độ gắn cặp hơn hẳn (≥ `phrasePairGapBits`) mới phân định.
  func testPairGapDecidesBetweenTwoPhrases() {
    let variants: [(word: String, edit: KeySpaceCorrector.Edit)] = [("bông", .repeatPlus), ("bóng", .repeatPlus)]
    let freq = ["bóng": 500, "bông": 500]
    let phrases: Set<String> = ["bóng đá", "bông đá"]
    let plain = TypoCorrector.rank(
      typedVariants: variants, leftContext: [], rightContext: "đá", lookup: lookup(freq: freq, phrases: phrases))
    XCTAssertFalse(plain.isConfident, "hai cụm ngang nhau")
    let r = TypoCorrector.rank(
      typedVariants: variants, leftContext: [], rightContext: "đá",
      lookup: lookup(freq: freq, phrases: phrases, bigrams: Self.pairTable))
    XCTAssertEqual(r.best?.word, "bóng")
    XCTAssertTrue(r.isConfident)
    XCTAssertGreaterThan(r.candidates[0].pairScore - r.candidates[1].pairScore, 10)
  }
}
