import Defaults
import XCTest

@testable import VKeyCore
@testable import vkey

/// Test hồi quy cho 5 lỗi đúng đắn ở phân hệ Tự sửa (GĐ 7 phần a):
/// 1. `KeySpaceCorrector` chuẩn hoá hoa/thường (`"Ddang"`, `"Ttooi"`).
/// 2. `UnknownSyllableRules.isCandidate` cho ALL-CAPS giữa câu (`"CUẨ"`, `"NHUYỆN"`).
/// 3. `CommitPolicy.evaluate` tôn trọng `spellCheckEnabled` ở `trustedCorrection` /
///    `realWordHabitCorrection` và không gọi `matchCase` 2 lần.
/// 4. `CommitPolicy.retroCorrection` không để Nhánh 4 (`repeatInsert`) chạy đè quyết định giữ
///    của Nhánh 1, nhưng vẫn chạy khi Bước 1 chưa nhận ứng viên nào.
/// 5. `SpellDecisionEngine.evaluate` không chặn `.suggest` cho chữ có dấu `needsRecovery == true`
///    khi `englishAutoRestoreEnabled == true`.
final class AutocorrectBugfixStage7RegressionTests: SpellResetTestCase {
  private var snapshot: DefaultsSnapshot?

  override func setUp() {
    super.setUp()
    AutocorrectDictionary.shared.warmUp()
    snapshot = DefaultsSnapshot(
      .autoTypoCorrection, .autoApplyHighConfidenceSuggestion, .spellCheckEnabled,
      .englishAutoRestoreEnabled, .unknownSyllablePolicy, .freeMarkModeEnabled,
      .statisticsEnabled, .typoCorrectionExceptions, .typoUndoOnce,
      .realWordHabitCorrection, .phraseRetroCorrection, .autoCapitalizeEnabled)
    Defaults[.autoTypoCorrection] = true
    Defaults[.autoApplyHighConfidenceSuggestion] = true
    Defaults[.spellCheckEnabled] = true
    Defaults[.englishAutoRestoreEnabled] = true
    Defaults[.unknownSyllablePolicy] = .restoreRaw
    Defaults[.freeMarkModeEnabled] = false
    Defaults[.statisticsEnabled] = false
    Defaults[.typoCorrectionExceptions] = []
    Defaults[.typoUndoOnce] = []
    Defaults[.realWordHabitCorrection] = true
    Defaults[.phraseRetroCorrection] = true
    Defaults[.autoCapitalizeEnabled] = false
  }

  override func tearDown() {
    snapshot?.restore()
    snapshot = nil
    super.tearDown()
  }

  // MARK: - 1. KeySpaceCorrector chuẩn hoá hoa/thường

  func testKeySpaceCorrectorDoesNotSwapOrDuplicateTitleCaseDdang() {
    let env = TypingEnvironment(
      options: .default,
      isInstantRestoreEnglish: { _ in false },
      isVietnameseWord: { _ in false })
    let marks = KeySpaceCorrector.markKeys(for: .Telex)
    let doubled = KeySpaceCorrector.doubledMarkLetters(for: .Telex)
    let classic = KeySpaceCorrector.variants(
      of: Array("Ddang"), markKeys: marks, doubledMarks: doubled)

    // Không được đảo 'D' và 'd' thành "dDang" (vốn gõ ra "đang" ≠ "Đang").
    XCTAssertFalse(
      classic.contains { String($0.keys).lowercased() == "ddang" },
      "không được sinh biến thể trùng chữ gốc chỉ khác hoa/thường")
    // Hai vị trí bỏ 'D'/'d' phải gộp thành đúng 1 biến thể "Dang" (giữ hoa đầu).
    let dangVariants = classic.filter { String($0.keys).lowercased() == "dang" }
    XCTAssertEqual(dangVariants.count, 1)
    XCTAssertEqual(String(dangVariants[0].keys), "Dang")
    XCTAssertEqual(dangVariants[0].edit, .dropDoubledMark)

    // Không gợi ý "đang" cho chính "Ddang" ("Đang").
    let typed = KeySpaceCorrector.typedVariants(keys: "Ddang", method: .Telex, env: env, extended: true)
    XCTAssertFalse(
      typed.contains { $0.word.nfcLowercased == "đang" },
      "typedVariants cho 'Ddang' không được tự gợi ý 'đang'")
    let cands = KeySpaceCorrector.candidates(
      keys: "Ddang", method: .Telex, env: env,
      isReal: { ["đang", "dang"].contains($0.nfcLowercased) }, limit: 5)
    XCTAssertFalse(cands.contains { $0.nfcLowercased == "đang" })
  }

  func testKeySpaceCorrectorDeduplicatesTitleCaseTtooiAcrossTiers() {
    let env = TypingEnvironment(
      options: .default,
      isInstantRestoreEnglish: { _ in false },
      isVietnameseWord: { _ in false })
    let marks = KeySpaceCorrector.markKeys(for: .Telex)
    let doubled = KeySpaceCorrector.doubledMarkLetters(for: .Telex)
    let classic = KeySpaceCorrector.variants(
      of: Array("Ttooi"), markKeys: marks, doubledMarks: doubled)

    // Chỉ còn ĐÚNG 1 biến thể bỏ lặp phụ âm đầu "Tooi" (không còn cặp trùng "tooi" + "Tooi" và
    // không còn "tTooi"); cùng biến thể bỏ nửa cặp dấu mũ "Ttoi" (`oo` → `o`).
    let halfFixes = classic.filter { $0.edit.isHalfFix }
    XCTAssertEqual(halfFixes.map { String($0.keys) }, ["Tooi", "Ttoi"])
    let dropDuplicates = classic.filter { $0.edit == .dropDuplicate }
    XCTAssertEqual(dropDuplicates.map { String($0.keys) }, ["Tooi"])
    XCTAssertFalse(classic.contains { String($0.keys).lowercased() == "ttooi" })

    // Không trùng ứng viên chữ chỉ khác hoa/thường ở cả cơ bản, mở rộng lẫn tầng sâu.
    let typedExt = KeySpaceCorrector.typedVariants(keys: "Ttooi", method: .Telex, env: env, extended: true)
    let extLower = typedExt.map(\.word.nfcLowercased)
    XCTAssertEqual(extLower.count, Set(extLower).count, "tầng cơ bản/mở rộng không được trùng từ khác hoa/thường")

    let deep = KeySpaceCorrector.typedDeepVariants(
      keys: "Ttooi", method: .Telex, env: env, includeAdjacentKey: true,
      original: KeySpaceCorrector.typed(Array("Ttooi"), method: .Telex, env: env),
      excluding: Set(typedExt.map(\.word)))
    let deepLower = deep.map(\.word.nfcLowercased)
    XCTAssertEqual(deepLower.count, Set(deepLower).count, "tầng sâu không được trùng từ khác hoa/thường")
    XCTAssertTrue(Set(deepLower).isDisjoint(with: Set(extLower)), "tầng sâu không được lặp lại từ đã có ở tầng trên")

    // Chuỗi toàn số VNI không có chữ hoa: `insertions(into:)` phải giữ chữ thường.
    XCTAssertTrue(
      KeySpaceCorrector.insertions(into: Array("112")).allSatisfy { !$0.1.isUppercase },
      "chuỗi toàn số VNI không được sinh biến thể chữ HOA")

    // PrefixTyper vẫn khớp tuyệt đối gõ tươi cho các từ TitleCase.
    for raw in ["Ddang", "Ttooi", "Kais"] {
      let chars = Array(raw)
      let typer = KeySpaceCorrector.PrefixTyper(chars, method: .Telex, env: env)
      for v in KeySpaceCorrector.variants(of: chars, markKeys: marks, doubledMarks: doubled)
        + KeySpaceCorrector.extendedVariants(of: chars, method: .Telex)
      {
        XCTAssertEqual(
          typer.typed(v.keys),
          KeySpaceCorrector.typed(v.keys, method: .Telex, env: env),
          "\(raw) → \(String(v.keys))")
      }
    }
  }

  // MARK: - 2. UnknownSyllableRules ALL-CAPS giữa câu

  func testUnknownSyllableRulesAcceptsAllCapsMidSentence() {
    // ALL-CAPS ≥ 2 chữ cái giữa câu (firstLetterAutoCapitalized == false) vẫn là ứng viên từ lạ.
    XCTAssertTrue(UnknownSyllableRules.isCandidate("CUẨ", firstLetterAutoCapitalized: false))
    XCTAssertTrue(UnknownSyllableRules.isCandidate("THOÀNG", firstLetterAutoCapitalized: false))
    XCTAssertTrue(UnknownSyllableRules.isCandidate("NHUYỆN", firstLetterAutoCapitalized: false))
    // TitleCase giữa câu (tên riêng) vẫn được miễn trừ.
    XCTAssertFalse(UnknownSyllableRules.isCandidate("Krông", firstLetterAutoCapitalized: false))
    XCTAssertFalse(UnknownSyllableRules.isCandidate("Thoàng", firstLetterAutoCapitalized: false))
    // TitleCase tự viết hoa đầu câu vẫn xét.
    XCTAssertTrue(UnknownSyllableRules.isCandidate("Krông", firstLetterAutoCapitalized: true))
    // 1 chữ hoa giữa câu vẫn miễn trừ; camelCase vẫn bị loại.
    XCTAssertFalse(UnknownSyllableRules.isCandidate("Â", firstLetterAutoCapitalized: false))
    XCTAssertFalse(UnknownSyllableRules.isCandidate("kRông", firstLetterAutoCapitalized: false))
    XCTAssertFalse(UnknownSyllableRules.isCandidate("KrÔng", firstLetterAutoCapitalized: true))
  }

  func testAllCapsUnknownSyllableMidSentenceFollowsPolicy() {
    let p = InputProcessor(method: .Telex)
    p.newWord()
    for c in "NHUYEENJ" { p.push(char: c) }
    XCTAssertFalse(p.wordBuffer.firstLetterAutoCapitalized)
    XCTAssertEqual(p.transformed.precomposedStringWithCanonicalMapping, "NHUYỆN")
    XCTAssertEqual(p.pendingCommitAction()?.action, .restoreRaw("NHUYEENJ"))

    withDefault(.unknownSyllablePolicy, .autoCorrect) {
      let q = InputProcessor(method: .Telex)
      q.newWord()
      for c in "NHUYEENJ" { q.push(char: c) }
      XCTAssertEqual(q.pendingCommitAction()?.action, .replace("HUYỆN"))
    }
  }

  // MARK: - 3. CommitPolicy: spellCheckEnabled & không gọi matchCase 2 lần

  func testCommitPolicyRespectsSpellCheckEnabledForTrustedAndRealWordHabit() {
    let env = TypingEnvironment.current
    var off = SpellDecisionConfig.currentFromDefaults
    off.spellCheckEnabled = false

    // Sổ lỗi gõ tin cậy: tắt spellCheckEnabled → không được tự sửa.
    var broken = WordBuffer()
    broken.newWord()
    for c in "bnaj" { broken.push(char: c, engine: Telex(), env: env) }
    var trustedLookup = TypoCorrector.Lookup.current
    trustedLookup.trustedTypos = TrustedTypoPairs(["bnaj": "bạn"])
    let evalTrustedOff = CommitPolicy.evaluate(
      word: broken, method: .Telex, env: env, leftContext: [], typoSuppressed: false,
      engine: SpellDecisionEngine.shared, config: off, exceptions: [],
      lookup: { trustedLookup }, autoApplySuggestion: { true },
      isEnglishWord: { LexiconManager.shared.isKnownEnglish($0) })
    XCTAssertNil(evalTrustedOff, "tắt spellCheckEnabled thì trustedCorrection không được kích hoạt")

    // Sửa từ có thật theo thói quen: tắt spellCheckEnabled → không được tự sửa.
    var realWord = WordBuffer()
    realWord.newWord()
    for c in "tuwju" { realWord.push(char: c, engine: Telex(), env: env) }
    var habitLookup = TypoCorrector.Lookup.current
    habitLookup.personal = PersonalUsage(phrases: ["tương tự": 5])
    habitLookup.realWordHabitCorrection = true
    let evalHabitOff = CommitPolicy.evaluate(
      word: realWord, method: .Telex, env: env, leftContext: ["tương"], typoSuppressed: false,
      engine: SpellDecisionEngine.shared, config: off, exceptions: [],
      lookup: { habitLookup }, autoApplySuggestion: { true },
      isEnglishWord: { LexiconManager.shared.isKnownEnglish($0) })
    XCTAssertEqual(evalHabitOff?.decision, .keepVietnamese)
    XCTAssertEqual(evalHabitOff?.action, CommitAction.none)
  }

  func testTrustedCorrectionReturnsLowercaseDecisionAndMatchesCaseOnceInAction() {
    let env = TypingEnvironment.current
    let cfg = SpellDecisionConfig.currentFromDefaults
    var trustedLookup = TypoCorrector.Lookup.current
    trustedLookup.trustedTypos = TrustedTypoPairs(["bnaj": "bạn"])

    for (raw, expectedAction) in [("Bnaj", "Bạn"), ("BNAJ", "BẠN"), ("bnaj", "bạn")] {
      XCTAssertEqual(
        CommitPolicy.trustedCorrection(
          rawInput: raw, lookup: trustedLookup, config: cfg, isEnglishWord: { _ in false }),
        "bạn",
        "trustedCorrection phải trả chữ thường để matchCase chỉ chạy một lần ở action()")

      var wb = WordBuffer()
      wb.newWord()
      for c in raw { wb.push(char: c, engine: Telex(), env: env) }
      let eval = CommitPolicy.evaluate(
        word: wb, method: .Telex, env: env, leftContext: [], typoSuppressed: false,
        engine: SpellDecisionEngine.shared, config: cfg, exceptions: [],
        lookup: { trustedLookup }, autoApplySuggestion: { true },
        isEnglishWord: { _ in false })
      XCTAssertEqual(eval?.decision, SpellDecision.correctTypo("bạn"), "decision giữ chữ thường cho '\(raw)'")
      XCTAssertEqual(eval?.action, CommitAction.replace(expectedAction), "action khớp hoa/thường cho '\(raw)'")
    }
  }

  // MARK: - 4. RetroCorrection: Nhánh 4 không đè quyết định giữ của Nhánh 1

  func testRetroBranch4DoesNotOverrideBranch1KeepDecision() {
    // Dựng tình huống cô lập kiểm đúng nhánh 1 vs nhánh 4 của `resolveAutoCorrectedRetro`:
    // - `previous`: "hhi" đã tự sửa một nửa thành "hi" (`dropDuplicate`).
    // - Từ sau: "cơm".
    // - Cụm từ điển "hì cơm" khiến bước 1 chọn `accepted = "hì"` (khớp cụm `.bigram` với "cơm").
    // - "hi" phổ biến hơn "hì" rất nhiều (Zipf 4.0 vs 1.5 → hơn ~8.3 bit ≥ `retroKeepCorrectionBits` 4.0),
    //   nên Nhánh 1 quyết định GIỮ "hi" (`accepted = nil`).
    // - Đồng thời "hai" (`repeatInsert`) phổ biến vượt trội (Zipf 6.0 → hơn "hi" ~6.6 bit ≥ 6.0,
    //   pairScore ngang 0): trước khi sửa, Nhánh 4 dùng `if` rời nên ghi đè thành "hai"!
    let env = TypingEnvironment(
      options: .default,
      isInstantRestoreEnglish: { _ in false },
      isVietnameseWord: { _ in false },
      isRealSyllable: { ["hi", "hì", "hai", "cơm"].contains($0) })
    let freq: [String: Int] = [
      "hi": 350,
      "hì": 200,
      "hai": 550,
      "cơm": 500,
    ]
    // Cụm ["hì", "cơm"] đủ mạnh (tần suất 600) để Bước 1 xếp "hì" đứng đầu & `isConfident == true`;
    // khi đó Nhánh 1 thấy "hi" hơn "hì" ~4,98 bit ≥ `retroKeepCorrectionBits` (4,0) nên quyết giữ "hi".
    // Đồng thời "hai" (`repeatInsert`) hơn "hi" ~6,64 bit ≥ `retroRepeatInsertBits` (6,0):
    // với bug `if` rời, Nhánh 4 chạy đè thành "hai"; sau khi sửa phải giữ nguyên (`nil`).
    let lookup = TypoCorrector.Lookup(
      frequency: { freq[$0] ?? 0 },
      containsPhrase: { $0 == ["hì", "cơm"] },
      phraseFrequency: { $0 == ["hì", "cơm"] ? 600 : 0 },
      adjacentKeyCorrection: false)
    let previous = LeftContext.PreviousWord(
      rawKeys: "hhi", shown: "hi", firstLetterAutoCapitalized: false,
      appBundleId: "", autoCorrected: true)

    let retro = CommitPolicy.retroCorrection(
      previous: previous, current: "cơm", method: .Telex, env: env,
      config: SpellDecisionConfig(), exceptions: [],
      lookup: { lookup }, isEnglishWord: { _ in false })
    XCTAssertNil(retro, "Nhánh 1 đã quyết định giữ 'hi' thì Nhánh 4 (repeatInsert) không được chạy đè")

    // Đối chứng: khi Bước 1 KHÔNG nhận ứng viên nào (không có cụm "hì cơm") và có ứng viên `better`
    // thường dưới ngưỡng Nhánh 3 ("hì"), Nhánh 4 vẫn phải chạy và nâng "hi" → "hai"!
    let lookupNoPhrase = TypoCorrector.Lookup(
      frequency: { freq[$0] ?? 0 },
      containsPhrase: { _ in false },
      adjacentKeyCorrection: false)
    let retroFallback = CommitPolicy.retroCorrection(
      previous: previous, current: "cơm", method: .Telex, env: env,
      config: SpellDecisionConfig(), exceptions: [],
      lookup: { lookupNoPhrase }, isEnglishWord: { _ in false })
    XCTAssertEqual(retroFallback, "hai", "Khi Bước 1 chưa nhận gì và Nhánh 3 dưới ngưỡng, Nhánh 4 vẫn phải chạy")
  }

  // MARK: - 5. SpellDecisionEngine: không chặn `.suggest` khi bật `englishAutoRestoreEnabled`

  private final class MockSuggestLexicon: SpellLexicon {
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

  func testSpellDecisionDoesNotBlockSuggestForDiacriticRecoveryWhenEnglishRestoreEnabled() {
    let lex = MockSuggestLexicon()
    lex.match = "nguyệt"
    let engine = SpellDecisionEngine(lexicon: lex)

    let restoreOn = SpellDecisionConfig(
      spellCheckEnabled: true, englishAutoRestoreEnabled: true, autoApplyTypoCorrection: true)
    let restoreOff = SpellDecisionConfig(
      spellCheckEnabled: true, englishAutoRestoreEnabled: false, autoApplyTypoCorrection: true)

    let dOn = engine.evaluate(rawInput: "nguyeet", transformed: "nguyêt", needsRecovery: true, config: restoreOn)
    let dOff = engine.evaluate(rawInput: "nguyeet", transformed: "nguyêt", needsRecovery: true, config: restoreOff)
    XCTAssertEqual(dOn, .suggest([SuggestionCandidate(word: "nguyệt", score: 1.0)]))
    XCTAssertEqual(dOn, dOff, "bật/tắt englishAutoRestoreEnabled không được chặn .suggest của chữ Việt hỏng có dấu")
    XCTAssertEqual(lex.lookups, 2)

    // Tắt autoApplyTypoCorrection: vẫn trả .suggest([]) mà không tra lexicon.
    lex.lookups = 0
    let autoOff = SpellDecisionConfig(
      spellCheckEnabled: true, englishAutoRestoreEnabled: true, autoApplyTypoCorrection: false)
    XCTAssertEqual(
      engine.evaluate(rawInput: "nguyeet", transformed: "nguyêt", needsRecovery: true, config: autoOff),
      .suggest([]))
    XCTAssertEqual(lex.lookups, 0)

    // Khi needsRecovery == false: vẫn đi nhánh từ lạ / keepVietnamese, không vào .suggest.
    XCTAssertEqual(
      engine.evaluate(rawInput: "nguyeet", transformed: "nguyêt", needsRecovery: false, config: restoreOn),
      .keepVietnamese)
    XCTAssertEqual(lex.lookups, 0)
  }

  // MARK: - 6. Phần (b): Nấc B5c (uncontested trùng chữ cho repeatPlus/adjacentKey/dropKey)

  func testRetroRechecksSameWordUncontestedForAdjacentKeyAndDropKeyOnly() {
    let env = TypingEnvironment.current
    let cfg = SpellDecisionConfig.currentFromDefaults
    let lookup = TypoCorrector.Lookup.current

    func retro(
      contextBefore: [String], raw: String, shown: String, next: String
    ) -> String? {
      var lc = LeftContext()
      for w in contextBefore {
        lc.push(w, brokenWord: nil) { _ in true }
      }
      let prevWord = LeftContext.PreviousWord(
        rawKeys: raw, shown: shown, firstLetterAutoCapitalized: false,
        appBundleId: "", autoCorrected: true)
      lc.push(shown, brokenWord: prevWord) { _ in true }
      guard let prev = lc.previous else { return nil }
      return CommitPolicy.retroCorrection(
        previous: prev, current: next, method: .Telex, env: env, config: cfg,
        exceptions: [], lookup: { lookup },
        isEnglishWord: { LexiconManager.shared.isKnownEnglish($0) })
    }

    // `adjacentKey` / `dropKey` trùng chữ đã sửa lúc xuôi → được Nhánh 3 xét lại theo ngữ cảnh hai bên.
    XCTAssertEqual(retro(contextBefore: ["ngồi"], raw: "geen", shown: "yên", next: "nhau"), "bên")
    XCTAssertEqual(retro(contextBefore: ["đứa", "hay"], raw: "nhgir", shown: "nhỉ", next: "học"), "nghỉ")
    XCTAssertEqual(retro(contextBefore: ["có"], raw: "theesm", shown: "thế", next: "tin"), "thêm")
    // Đối chứng: `dropAdjacentExtra` (bảo toàn cấu trúc chữ gõ) không bị Nhánh 3 phá vỡ.
    XCTAssertNil(retro(contextBefore: ["càng"], raw: "hocjh", shown: "học", next: "càng"))
  }

  // MARK: - 7. Phần (b): Nấc B3b (isDominatedBase hỗ trợ personalCollocation)

  func testIsDominatedBaseSupportsPersonalCollocationWithoutOverridingEvidencedBase() {
    let baseNoEvidence = TypoCorrector.Candidate(
      word: "toan", edit: .dropDuplicate, context: .none, zipf: 3.5, score: 2.1)
    var baseWithCorpus = baseNoEvidence
    baseWithCorpus.corpusCollocation = true

    var topPersonal = TypoCorrector.Candidate(
      word: "toán", edit: .repeatPlus, context: .personalPhrase, zipf: 4.5, score: 2.7,
      personalCollocation: true)
    XCTAssertTrue(TypoCorrector.isDominatedBase(baseNoEvidence, by: topPersonal))
    XCTAssertFalse(
      TypoCorrector.isDominatedBase(baseWithCorpus, by: topPersonal),
      "base đã có bằng chứng ngữ cảnh thì không bị personalCollocation đè")

    // Dưới ngưỡng personalCollocation (chỉ là .personalPhrase thường) thì không đè.
    topPersonal.personalCollocation = false
    XCTAssertFalse(TypoCorrector.isDominatedBase(baseNoEvidence, by: topPersonal))

    // Xếp hạng thực tế: cụm cá nhân đạt ngưỡng (`personalEvidenceMinCount`) giúp "toán" (`repeatPlus`,
    // điểm 2,29) đứng đầu và thắng chắc chắn trước "toan" (`dropDuplicate`, điểm 2,10 — cách biệt chỉ
    // 0,19 < 1,0, nên chỉ nhờ `isDominatedBase` với `personalCollocation` mới đạt `isConfident == true`).
    let lookup = TypoCorrector.Lookup(
      frequency: { ["toan": 350, "toán": 500][$0] ?? 0 },
      containsPhrase: { _ in false },
      personal: PersonalUsage(phrases: ["kiểm toán": TypoCorrector.personalEvidenceMinCount]))
    let ranked = TypoCorrector.rank(
      typedVariants: [("toan", .dropDuplicate), ("toán", .repeatPlus)],
      leftContext: ["kiểm"], lookup: lookup)
    XCTAssertEqual(ranked.best?.word, "toán")
    XCTAssertTrue(ranked.best?.personalCollocation ?? false)
    XCTAssertTrue(ranked.isConfident)
  }
}
