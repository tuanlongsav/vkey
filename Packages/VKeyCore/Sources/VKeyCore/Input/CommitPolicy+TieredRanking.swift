//
//  CommitPolicy+TieredRanking.swift
//  VKeyCore
//
//  Chính sách xếp hạng 3 tầng tiến (`typoRanking`, `tieredRanking`, `fullRanking`),
//  xử lý sửa một nửa (`resolvingHalfFix`), sửa không đối thủ (`uncontestedGuess`),
//  nâng bản thêm dấu qua cụm (`promotingMarkedOverPhraseRepeat`) và các bộ lọc hậu kiểm.
//

import Foundation

extension CommitPolicy {
  /// Xếp hạng ứng viên sửa cho `rawInput` — tính lười, nhiều lần đọc chỉ tính một lần.
  /// `lookup` cũng chỉ được gọi khi thật sự xếp hạng.
  ///
  /// Ba tầng: tầng cơ bản (lặp / bỏ / đảo phím, phụ âm đầu); khi chữ gõ ra không có thật và
  /// có ngữ cảnh bên trái, thêm tầng mở rộng (chèn phím dấu, phím kề) và tầng sâu (chèn chữ bị
  /// bỏ sót, lỗi kép lặp phím + một bước). Chỉ sửa TẤT ĐỊNH đã chắc và khớp cụm được nhận ngay
  /// ở tầng cơ bản; còn lại xếp hạng gộp cả ba tầng: gộp mà chắc và khớp cụm thì dùng; gộp mà
  /// có cụm cạnh tranh (`liên` + `hieej`: "liên hệ" / "liên hiệp") thì không đoán theo một sửa
  /// phỏng đoán của tầng trước; không có cụm nào thì giữ lựa chọn của hai tầng đầu (tầng mở
  /// rộng chỉ dùng khi chắc chắn, và khi tầng cơ bản đã chắc, chỉ khi nó chọn từ khác khớp cụm).
  /// `includeDeepTier: false` bỏ tầng sâu (xếp hạng cho chữ tiếng Anh, xem `TypoContext`).
  public static func typoRanking(
    rawInput: String,
    method: TypingMethods,
    env: TypingEnvironment,
    leftContext: [String],
    lookup: @escaping () -> TypoCorrector.Lookup,
    includeDeepTier: Bool = true
  ) -> LazyBox<TypoCorrector.Result> {
    LazyBox {
      let replayEnv = replayEnvironment(from: env)
      let table = lookup()
      let rawChars = Array(rawInput)
      // Một bộ gõ theo tiền tố + một đệm biến thể cho cả ba tầng.
      let typer = KeySpaceCorrector.PrefixTyper(rawChars, method: method, env: replayEnv)
      let cache = KeySpaceCorrector.VariantCache(
        chars: rawChars, method: method, includeAdjacentKey: table.adjacentKeyCorrection)
      let (basicVariants, original) = KeySpaceCorrector.typedVariantsWithOriginal(
        keys: rawInput, method: method, env: replayEnv, typer: typer, cache: cache)
      let ranked = tieredRanking(
        rawInput: rawInput, method: method, replayEnv: replayEnv, leftContext: leftContext,
        table: table, typer: typer, cache: cache, basicVariants: basicVariants, original: original,
        includeDeepTier: includeDeepTier)
      let kept = abstainingOnReduplicationHalf(ranked, original: original, env: env, lookup: table)
      let escaped = abstainingOnRareToneEscape(kept, rawInput: rawInput, method: method, typer: typer)
      return abstainingOnTeenCodeK(escaped, rawInput: rawInput, method: method)
    }
  }

  /// Phím dấu thanh Telex gõ đúp ở cuối (`poss`, `passs`) là cách THOÁT dấu để giữ chữ cái, không
  /// chỉ là gõ lặp phím: bỏ phím đúp đó (`dropDuplicate` / `collapseRun`) ra một chữ hiếm, không
  /// bằng chứng ngữ cảnh ("pó", "pá") thì bỏ dở — giữ chữ người gõ đã thoát dấu (máy "pos"). Chữ
  /// đủ phổ biến (Zipf ≥ `TypoCorrector.toneEscapeMinZipf`) vẫn được sửa như cũ (`lamff` → "làm",
  /// `vieetjj` → "việt"). Chỉ xét ứng viên ra đúng từ việc rút ngắn chuỗi phím dấu đúp cuối.
  static func abstainingOnRareToneEscape(
    _ r: TypoCorrector.Result,
    rawInput: String,
    method: TypingMethods,
    typer: KeySpaceCorrector.PrefixTyper
  ) -> TypoCorrector.Result {
    guard method == .Telex, r.isConfident, let best = r.best, best.edit.isRepeatedKey,
          !best.hasContextEvidence, best.zipf < TypoCorrector.toneEscapeMinZipf
    else { return r }
    let keys = Array(rawInput)
    let lowered = rawInput.lowercased()
    guard let last = lowered.last, "sfrxj".contains(last) else { return r }
    let run = lowered.reversed().prefix(while: { $0 == last }).count
    guard run >= 2 else { return r }
    let escaped = (1..<run).contains { typer.typed(Array(keys.dropLast($0))).nfcLowercased == best.word }
    return escaped ? TypoCorrector.abstaining(r) : r
  }

  /// Tiếng lóng chat đuôi `k` (`KeySpaceCorrector.looksLikeTeenCodeK`: `hok`, `thik`, `bik`,
  /// `mik`) chỉ được sửa tất định (phím lặp, chính tả phụ âm đầu); `false` với mọi sửa phỏng đoán
  /// (bỏ / đảo / chèn phím, phím dấu, phím kề, lỗi kép), kể cả có bằng chứng cụm hay không có
  /// đối thủ: `em` + `hok` không thành "họ" ("em họ" là cụm từ điển), `anh` + `thik` không thành
  /// "thi". Riêng sửa ngược (`retroCorrection`) còn nhận cách sửa cùng cụm với từ sau.
  static func allowsTeenCodeKFix(
    _ candidate: TypoCorrector.Candidate, rawInput: String, method: TypingMethods
  ) -> Bool {
    candidate.edit.isDeterministic || !KeySpaceCorrector.looksLikeTeenCodeK(rawInput, method: method)
  }

  /// `r` bỏ dở khi ứng viên đầu là sửa phỏng đoán cho phím thô dạng tiếng lóng đuôi `k`
  /// (`allowsTeenCodeKFix`).
  static func abstainingOnTeenCodeK(
    _ r: TypoCorrector.Result, rawInput: String, method: TypingMethods
  ) -> TypoCorrector.Result {
    guard r.isConfident, let best = r.best,
          !allowsTeenCodeKFix(best, rawInput: rawInput, method: method)
    else { return r }
    return TypoCorrector.abstaining(r)
  }

  /// Chữ gõ ra là âm tiết có thật (dù chỉ ở mức sàn tần suất) mà cùng ứng viên tạo thành một cụm
  /// từ điển — nửa đầu của từ láy đang gõ dở ("dốc" + `thoai` → "thoai thoải", không phải
  /// "thoải"): không áp sửa phỏng đoán theo cụm với từ trước.
  static func abstainingOnReduplicationHalf(
    _ r: TypoCorrector.Result,
    original: String,
    env: TypingEnvironment,
    lookup table: TypoCorrector.Lookup
  ) -> TypoCorrector.Result {
    guard r.isConfident, let best = r.best, best.edit.requiresContext else { return r }
    let typed = original.nfcLowercased
    guard !typed.isEmpty, typed != best.word, env.isRealSyllable(original.nfcDictionaryToken),
          table.containsPhrase([typed, best.word])
    else { return r }
    return TypoCorrector.abstaining(r)
  }

  /// Ba tầng xếp hạng của `typoRanking` (biến thể cơ bản đã gõ sẵn).
  private static func tieredRanking(
    rawInput: String,
    method: TypingMethods,
    replayEnv: TypingEnvironment,
    leftContext: [String],
    table: TypoCorrector.Lookup,
    typer: KeySpaceCorrector.PrefixTyper,
    cache: KeySpaceCorrector.VariantCache,
    basicVariants: [(word: String, edit: KeySpaceCorrector.Edit)],
    original: String,
    includeDeepTier: Bool
  ) -> TypoCorrector.Result {
    var basic = TypoCorrector.rank(
      typedVariants: basicVariants, leftContext: leftContext, lookup: table)
    basic.originalIsWord = table.frequency(original.nfcLowercased) > TypoCorrector.floorFrequency
    guard !basic.originalIsWord else { return basic }
    if leftContext.isEmpty {
      // Không có ngữ cảnh trái (đầu câu, sau dấu câu): chỉ xét lại một lỗi kép sửa một nửa
      // (`ongg` → "ong", "ông" phổ biến hơn hẳn), theo tần suất: bỏ dở để từ sau sửa ngược.
      // Sửa phỏng đoán không có đối thủ (`uncontestedGuess`) cũng chờ từ sau (`retroCorrection`).
      guard includeDeepTier, basic.isConfident, let s = basic.best, s.edit.isHalfFix,
            let full = fullRanking(
              rawInput: rawInput, method: method, env: replayEnv, leftContext: [], lookup: table,
              original: original, previous: basicVariants, typer: typer, cache: cache),
            let r = resolvingHalfFix(s, in: full)
      else { return basic }
      return r
    }
    // Sửa tất định đã chắc VÀ khớp cụm (`học` + `sinhh`): không gì thay được, trừ bản thêm dấu
    // của chính chữ bỏ phím lặp mà cụm của nó mạnh hơn hẳn (`gia` + `ddinnh` → "đình", không phải
    // "đinh") (`promotingMarkedOverPhraseRepeat`, GĐ17).
    if basic.isConfident, let best = basic.best, best.context >= .bigram, best.edit.isDeterministic {
      if includeDeepTier, best.edit.isRepeatedKey,
         let r = promotingMarkedOverPhraseRepeat(
           best, rawInput: rawInput, method: method, replayEnv: replayEnv, leftContext: leftContext,
           table: table, typer: typer, cache: cache, basicVariants: basicVariants, original: original) {
        return r
      }
      return basic
    }
    let (extendedVariants, _) = KeySpaceCorrector.typedVariantsWithOriginal(
      keys: rawInput, method: method, env: replayEnv, extended: true,
      includeAdjacentKey: table.adjacentKeyCorrection, reusingBasic: basicVariants,
      knownOriginal: original, typer: typer, cache: cache)
    var extended = TypoCorrector.rank(
      typedVariants: extendedVariants, leftContext: leftContext, lookup: table)
    extended.originalIsWord = false
    // Lựa chọn của hai tầng đầu. Tầng cơ bản chắc nhưng không có bằng chứng cụm (vd phụ âm đầu
    // `gef` → "ghè"): chỉ đổi khi tầng mở rộng chắc chắn với một từ khác khớp cụm (`bạn` +
    // `gef` → "bè").
    let staged: TypoCorrector.Result
    if basic.isConfident {
      if extended.isConfident, let e = extended.best, e.context >= .bigram, e.word != basic.best?.word {
        staged = extended
      } else {
        staged = basic
      }
    } else {
      staged = extended.isConfident ? extended : basic
    }
    let deep = includeDeepTier
      ? fullRanking(
        rawInput: rawInput, method: method, env: replayEnv, leftContext: leftContext,
        lookup: table, original: original, previous: extendedVariants, typer: typer, cache: cache)
      : nil
    var full = deep ?? extended
    // Sửa phỏng đoán có bằng chứng ngữ cảnh (cụm từ điển, kết hợp quen) mà các đối thủ là sửa
    // phỏng đoán không có bằng chứng (`tiếp tục` + `teho` → "theo", `rồi ông` + `bwts` → "bắt"):
    // cách biệt nới còn `evidenceConfidenceMargin`. Không nới khi chữ gõ ra đã là âm tiết có
    // thật (chữ gõ đúng mà hiếm: `đọc` + `vanh` không thành "canh") hay phím thô dạng viết tắt.
    if !full.isConfident, let top = full.best, top.hasContextEvidence,
       top.edit.isGuessEdit
         || top.edit.isDoubleFix && rawInput.count >= TypoCorrector.relaxedRepeatPlusMinKeys,
       !replayEnv.isRealSyllable(original.nfcDictionaryToken),
       !KeySpaceCorrector.looksLikeAbbreviation(rawInput, method: method) {
      full = TypoCorrector.relaxingEvidenceMargin(full)
    }
    if full.isConfident, let top = full.best, top.hasContextEvidence { return full }
    // Có cụm (từ điển, hay kết hợp quen trên Wikipedia — `Candidate.hasContextEvidence`)
    // cạnh tranh mà gộp không chắc: không đoán theo một sửa phỏng đoán, cũng không
    // theo một sửa lặp phím mà chính cụm cho thấy còn thiếu dấu (`lịch` + `ssuw`: "sử" /
    // "sự" đều thành cụm, "sư" thì không).
    if let s = staged.best, staged.isConfident {
      // Kết hợp quen trên Wikipedia trỏ đúng chữ tầng cơ bản đã chắc chắn thì là đồng thuận,
      // không phải cạnh tranh (`bố` + `cuaar`: "của").
      if let top = full.best, top.hasContextEvidence, !s.edit.isDeterministic,
         top.context >= .bigram || top.word != s.word {
        return full
      }
      // Ứng viên có bằng chứng ngữ cảnh đầu tiên (không nhất thiết đứng đầu: `trị` + `ccua`,
      // "cua" nhiều điểm hơn "của") mà sửa lặp phím chỉ là nửa đầu của nó: đưa nó lên đầu,
      // chắc chắn hay không tính lại so với các ứng viên còn lại.
      if let t = full.candidates.first(where: \.hasContextEvidence),
         TypoCorrector.isDominatedBase(s, by: t),
         t == full.best
           || (t.corpusCollocation || t.personalCollocation)
             && (t.pairScore > s.pairScore || t.zipf - s.zipf >= TypoCorrector.halfFixAbstainZipfGap) {
        // Đối thủ không bằng chứng mà kém hợp ngữ cảnh hơn hẳn (`dominantMarkedRivalBits`) không
        // còn chặn độ chắc chắn (`sự hùng cũng` + `noii`: "nói", không phải "nơi"); phím thô 3
        // phím (`cco`: "có" / "cho" / "cô") quá mơ hồ nên vẫn so như cũ.
        let tBits = TypoCorrector.contextualBits(t)
        let overrulesWeakRivals = rawInput.count >= TypoCorrector.relaxedRepeatPlusMinKeys
        return TypoCorrector.promoting(t, in: full) { other in
          overrulesWeakRivals && !other.hasContextEvidence
            && tBits - TypoCorrector.contextualBits(other) >= TypoCorrector.dominantMarkedRivalBits
        }
      }
      // Sửa rẻ không bằng chứng (chính tả `k`/`c`: `koong` → "công"; bỏ đúp dấu mũ: `naanj` →
      // "nạn") đối đầu một sửa sâu hơn có bằng chứng ngữ cảnh ("tôi không", "dám nhận"): bảng
      // cặp âm tiết phân xử. Ứng viên kia gắn với từ trước hơn rõ thì sửa rẻ bị gạt, cùng mọi
      // ứng viên không bằng chứng mà cặp với từ trước hiếm hơn ngẫu nhiên ("tôi ông"); còn chắc
      // hay không tính lại so với các ứng viên còn lại (không chắc thì bỏ dở).
      if !s.hasContextEvidence, s.edit == .initialSpelling || s.edit == .dropDoubledMark,
         let t = full.candidates.first(where: { $0.hasContextEvidence && $0.word != s.word }),
         t.pairScore - s.pairScore >= TypoCorrector.cheapFixOverruleGapBits {
        return TypoCorrector.promoting(t, in: full) { other in
          other == s
            || !other.hasContextEvidence && other.pairScore <= TypoCorrector.weakPhrasePairBits
              && t.pairScore - other.pairScore >= TypoCorrector.cheapFixOverruleGapBits
        }
      }
      if let r = resolvingHalfFix(
        s, in: full, doubledInitial: KeySpaceCorrector.hasDoubledInitialConsonant(rawInput, method: method)) {
        return r
      }
      // Lỗi kép (lặp phím + quên dấu, `noii`): bỏ phím lặp ra một chữ hiếm không bằng chứng ngữ
      // cảnh ("noi"), mà bản thêm dấu phổ biến hơn hẳn ("nói") dù cũng chưa đủ bằng chứng: bỏ dở,
      // đừng sửa một nửa. Chữ thô còn lại vẫn được sửa ngược theo từ sau.
      if s.edit.isRepeatedKey, !s.hasContextEvidence, !s.opensPhrase,
         let t = full.candidates.first(where: { TypoCorrector.addsOnlyMarks($0.word, to: s.word) }),
         t.zipf - s.zipf >= TypoCorrector.halfFixAbstainZipfGap {
        return TypoCorrector.abstaining(full)
      }
      // Bỏ nửa cặp dấu mũ ra một chữ hiếm không bằng chứng ngữ cảnh (`thaas` → "thá"), mà chèn
      // một chữ bị sót ra chữ phổ biến hơn hẳn ("thấy"): bỏ dở.
      if s.edit.isHalfFix, !s.hasContextEvidence, !s.opensPhrase,
         full.candidates.contains(where: {
           $0.edit == .insertKey && $0.zipf - s.zipf >= TypoCorrector.halfFixAbstainZipfGap
         }) {
        return TypoCorrector.abstaining(full)
      }
    }
    // Sửa phỏng đoán không có bằng chứng ngữ cảnh nhưng không có đối thủ trong cả ba tầng
    // (`nooikj` → "nội", `labgf` → "làng"): tự áp.
    if includeDeepTier,
       let u = uncontestedGuess(
         full, staged: staged, rawInput: rawInput, method: method, env: replayEnv, original: original,
         halfFixes: basicVariants.filter { $0.edit.isRepeatedKey }.map(\.word)) {
      return u
    }
    // Chính tả phụ âm đầu không bằng chứng ngữ cảnh (`kaf` → "cà", `kam2` → "càm") mà một phím kề,
    // một chữ bị sót hay một phím thừa kề phím dấu cho chữ hợp ngữ cảnh gần bằng hoặc hơn ("là",
    // "làm"; `kachs`: "khách"): phím `k`/`c`/`g` ở đầu nhiều khi là gõ trượt, không phải sai chính
    // tả. Bỏ dở, chữ thô còn lại để từ sau sửa ngược (GĐ12).
    if let s = staged.best, staged.isConfident, s.edit == .initialSpelling, !s.hasContextEvidence,
       full.candidates.contains(where: { r in
         r.word != s.word
           && (r.edit == .adjacentKey || r.edit == .insertKey || r.edit == .dropAdjacentExtra)
           && TypoCorrector.contextualBits(r) - TypoCorrector.contextualBits(s)
             >= -TypoCorrector.initialSpellingRivalBits
       }) {
      return TypoCorrector.abstaining(full)
    }
    return staged
  }

  /// Bỏ phím lặp đã chắc và khớp cụm (`s`: `gia` + `ddinnh` → "đinh"), nhưng gõ lặp thường đi kèm
  /// quên dấu: bản thêm dấu của đúng chữ đó (`TypoCorrector.addsOnlyMarks`) có bằng chứng ngữ cảnh
  /// và hợp ngữ cảnh hơn ít nhất `TypoCorrector.phraseRepeatMarkedBits` ("gia đình", "địa chỉ",
  /// "biên phòng"): sửa thành bản ấy khi nó vẫn chắc chắn so với các ứng viên còn lại; còn không
  /// thì `nil` (giữ `s`). Gõ lặp thuần không đổi: chữ người gõ đã khớp cụm, bản thêm dấu hiếm khi
  /// có cụm mạnh hơn hẳn (GĐ17).
  static func promotingMarkedOverPhraseRepeat(
    _ s: TypoCorrector.Candidate, rawInput: String, method: TypingMethods, replayEnv: TypingEnvironment,
    leftContext: [String], table: TypoCorrector.Lookup, typer: KeySpaceCorrector.PrefixTyper,
    cache: KeySpaceCorrector.VariantCache? = nil,
    basicVariants: [(word: String, edit: KeySpaceCorrector.Edit)], original: String
  ) -> TypoCorrector.Result? {
    let (extendedVariants, _) = KeySpaceCorrector.typedVariantsWithOriginal(
      keys: rawInput, method: method, env: replayEnv, extended: true,
      includeAdjacentKey: table.adjacentKeyCorrection, reusingBasic: basicVariants,
      knownOriginal: original, typer: typer, cache: cache)
    guard let full = fullRanking(
      rawInput: rawInput, method: method, env: replayEnv, leftContext: leftContext,
      lookup: table, original: original, previous: extendedVariants, typer: typer, cache: cache),
      let t = bestContextualCandidate(
        in: full.candidates,
        where: { $0.hasContextEvidence && TypoCorrector.addsOnlyMarks($0.word, to: s.word) })
    else { return nil }
    let tBits = TypoCorrector.contextualBits(t)
    let bits = TypoCorrector.phraseRepeatMarkedBits
    guard tBits - TypoCorrector.contextualBits(s) >= bits else { return nil }
    let r = TypoCorrector.promoting(t, in: full) { other in
      tBits - TypoCorrector.contextualBits(other) >= bits
    }
    return r.isConfident ? r : nil
  }

  /// `full` (xếp hạng gộp cả ba tầng) với ứng viên đầu tự áp như sửa phỏng đoán không có đối thủ
  /// (`TypoCorrector.markingUncontested`), hoặc `nil`. Chỉ khi: tầng sâu đã xét đủ (phím thô không
  /// quá `maxInsertKeyKeys`, nên cả chèn chữ), chữ gõ ra không có thật, phím thô có nguyên âm (VNI:
  /// hoặc phím số dấu, `l7p1` → "lớp") và không dạng viết tắt, `staged` (lựa chọn của các tầng
  /// trước) không chắc một chữ khác bằng một sửa tự áp được (sửa an toàn, có bằng chứng; một sửa
  /// phỏng đoán không bằng chứng thì không: `khac` → "khác", không phải "kha"), và chữ sửa có dấu
  /// hoặc phím thô từ `uncontestedUnmarkedMinKeys` phím (`lol` không thành "lo"). Phím lặp chắc
  /// chắn là lỗi nên lỗi kép `repeatPlus` mà bước hai chỉ thêm dấu cũng được xét như sửa phỏng đoán
  /// (`thiếu` + `khhach` → "khách": bỏ phím lặp ra "khach" không phải chữ, chỉ còn bước quên dấu;
  /// GĐ21: mọi vị trí phím lặp, `đâu` + `bietts` → "biết").
  static func uncontestedGuess(
    _ full: TypoCorrector.Result,
    staged: TypoCorrector.Result,
    rawInput: String,
    method: TypingMethods,
    env: TypingEnvironment,
    original: String,
    halfFixes: [String] = []
  ) -> TypoCorrector.Result? {
    guard rawInput.count <= KeySpaceCorrector.maxInsertKeyKeys else { return nil }
    // Lỗi kép gõ lặp phím: chỉ khi bước thứ hai chỉ THÊM dấu vào chữ bỏ phím lặp (`halfFixes`, chữ
    // gõ ra từ các bản bỏ phím lặp, có thể không có thật): `khhach` ("khach") → "khách", `bietts`
    // ("biets") → "biết"; `nggy` ("ngy") không thành "ngu" — đổi chữ cái (phím kề) mà gõ sót một
    // chữ ("ngay") thì lỗi kép không gõ lại được. Trước GĐ21 chỉ khi phím lặp ở phụ âm đầu.
    let repeatPlusAllowed = full.best.map { top in
      let topFolded = top.word.vietnameseFolded
      return halfFixes.contains { $0.nfcLowercased.vietnameseFolded == topFolded }
    } == true
    if staged.isConfident, let s = staged.best, s.word != full.best?.word, s.isAutoApplicable {
      return nil
    }
    let lowered = rawInput.lowercased()
    guard lowered.contains(where: { "aeiouy".contains($0) })
            || method == .VNI && lowered.contains(where: { "123456789".contains($0) }),
          !env.isRealSyllable(original.nfcDictionaryToken),
          let u = TypoCorrector.markingUncontested(
            full, allowsRepeatPlus: repeatPlusAllowed, original: original),
          let top = u.best,
          // Dạng viết tắt chỉ do phím thứ hai gõ trượt sang phím kề phím đầu thì vẫn sửa được
          // bằng cách bỏ chính phím đó (`tôi` + `lkusc` → "lúc", GĐ22).
          !KeySpaceCorrector.looksLikeAbbreviation(rawInput, method: method)
            || top.edit == .dropNeighborExtra
              && KeySpaceCorrector.isAbbreviationOnlyByNeighborSlip(rawInput, method: method)
              && top.word.vietnameseFolded.first == lowered.first
              && top.zipf >= TypoCorrector.neighborSlipAbbreviationMinZipf,
          rawInput.count >= TypoCorrector.uncontestedUnmarkedMinKeys || VietnameseText.hasDiacritic(top.word)
    else { return nil }
    return u
  }

  /// Sửa rẻ `s` (bỏ phím lặp / nửa cặp dấu mũ, chính tả phụ âm đầu), không có bằng chứng ngữ
  /// cảnh, mà cùng phím thô còn cách đọc khác `t` trong `full` hợp ngữ cảnh hơn
  /// (`TypoCorrector.contextualBits`: tần suất + độ gắn với từ trước). Cách đọc khác, xét theo thứ
  /// tự: (1) lỗi kép — bỏ phím lặp và quên dấu, `t` là đúng chữ `s` THÊM dấu (`noii`: "noi" /
  /// "nói"); (2) hai phím giống nhau là gõ trượt sang phím kề (`lajj`: "lạ" / "lại"); (3) gõ sót
  /// một chữ, cho bỏ đúp dấu mũ và chính tả phụ âm đầu (`naanj`: "nạn" / "nhận", `cim`: "kim" /
  /// "chim"). `t` hơn hẳn và gắn với từ trước (`halfFixPromoteBits`, `halfFixPromoteMinPairBits`):
  /// sửa thành `t` (`kẻ` + `qquaay` → "quấy", không phải "quây"); hơn ít nhất `halfFixAbstainBits`
  /// (1) hay `halfFixRivalAbstainBits` (2, 3): bỏ dở (`gặp` + `bba`: "ba" hay "bà"), từ sau còn
  /// sửa ngược được; còn lại `nil` (giữ `s`). `doubledInitial` (phím lặp ở phụ âm đầu, chỉ khi có
  /// ngữ cảnh trái; đầu câu vẫn chờ từ sau): bản thêm dấu được nâng theo ngưỡng riêng
  /// (`TypoCorrector.doubledInitialPromoteBits`…) trước các luật trên.
  static func resolvingHalfFix(
    _ s: TypoCorrector.Candidate, in full: TypoCorrector.Result, doubledInitial: Bool = false
  ) -> TypoCorrector.Result? {
    guard !s.hasContextEvidence, !s.opensPhrase else { return nil }
    let repeated = s.edit.isHalfFix
    guard repeated || s.edit == .initialSpelling else { return nil }
    let sBits = TypoCorrector.contextualBits(s)
    func best(_ isRival: (TypoCorrector.Candidate) -> Bool) -> TypoCorrector.Candidate? {
      bestContextualCandidate(in: full.candidates, where: isRival)
    }
    func promote(_ t: TypoCorrector.Candidate, overruled: @escaping (TypoCorrector.Candidate) -> Bool) -> TypoCorrector.Result {
      var marked = t
      marked.markedByContext = true
      return TypoCorrector.promoting(marked, in: full, overruled: overruled)
    }
    func weigh(_ t: TypoCorrector.Candidate?, abstainBits: Double) -> TypoCorrector.Result? {
      guard let t else { return nil }
      let tBits = TypoCorrector.contextualBits(t)
      let gap = tBits - sBits
      if gap >= TypoCorrector.halfFixPromoteBits, t.pairScore >= TypoCorrector.halfFixPromoteMinPairBits {
        return promote(t) { other in
          tBits - TypoCorrector.contextualBits(other) >= TypoCorrector.halfFixPromoteBits
        }
      }
      return gap >= abstainBits ? TypoCorrector.abstaining(full) : nil
    }
    let marked = repeated ? best { TypoCorrector.addsOnlyMarks($0.word, to: s.word) } : nil
    // Phím lặp ở phụ âm đầu (`ttre`, `llam`, `nnoi`): chắc chắn là lỗi, nên bản thêm dấu chỉ cần
    // hơn bản sửa một nửa `doubledInitialPromoteBits` (không cần gắn với từ trước) và hơn mọi đối
    // thủ khác `doubledInitialRivalBits` (`nếu mũ` + `ttre` → "trẻ"; `thôn` + `nnoi` vẫn bỏ dở:
    // "nói" / "nơi" sát nhau), trừ khi bản sửa một nửa là chữ rất phổ biến
    // (`doubledInitialMaxHalfFixZipf`: `đem` + `mmays` không thành "mấy", có thể chỉ là "máy" gõ lặp).
    // Đối thủ `repeatInsert` không có bằng chứng ngữ cảnh không tính (`TypoCorrector.isQuietRival`, GĐ16).
    if doubledInitial, s.edit.isRepeatedKey, let t = marked {
      let tBits = TypoCorrector.contextualBits(t)
      if s.zipf < TypoCorrector.doubledInitialMaxHalfFixZipf,
         tBits - sBits >= TypoCorrector.doubledInitialPromoteBits,
         !full.candidates.contains(where: {
           $0.word != t.word && $0.word != s.word && !TypoCorrector.isQuietRival($0)
             && tBits - TypoCorrector.contextualBits($0) < TypoCorrector.doubledInitialRivalBits
         }) {
        return promote(t) { other in
          other == s || TypoCorrector.isQuietRival(other)
            || tBits - TypoCorrector.contextualBits(other) >= TypoCorrector.doubledInitialRivalBits
        }
      }
    }
    if repeated, let r = weigh(marked, abstainBits: TypoCorrector.halfFixAbstainBits) {
      return r
    }
    // Hai phím giống nhau liền nhau cũng là dấu vết của gõ trượt sang phím kề (`thoại của thu`
    // + `lajj`: định gõ `laij` "lại"); cặp dấu mũ hay phụ âm đầu sai luật cũng là dấu vết của gõ
    // sót một chữ (`dám` + `naanj`: `nhaanj` "nhận"; `săn` + `cim`: `chim`).
    var rivalEdits: Set<KeySpaceCorrector.Edit> = []
    if repeated { rivalEdits.insert(.adjacentKey) }
    // Gõ lặp + sót chữ (`repeatInsert`) có bằng chứng ngữ cảnh mà hợp ngữ cảnh hơn rất nhiều
    // (`TypoCorrector.repeatInsertRivalPromoteBits`): sửa thành nó (`khác` + `nhha` →
    // "nhau", `kinh` + `dannh` → "doanh"). Ngưỡng cao vì một lỗi (gõ lặp) dễ hơn hai lỗi: thấp
    // hơn thì "thợ" + `awwn` thành "săn", "có" + `ttaf` thành "tài" (GĐ17).
    if s.edit.isRepeatedKey,
       let r = best({ $0.edit == .repeatInsert && $0.hasContextEvidence }) {
      let rBits = TypoCorrector.contextualBits(r)
      if rBits - sBits >= TypoCorrector.repeatInsertRivalPromoteBits,
         r.pairScore >= TypoCorrector.halfFixPromoteMinPairBits {
        return promote(r) { other in
          rBits - TypoCorrector.contextualBits(other) >= TypoCorrector.halfFixPromoteBits
        }
      }
    }
    if s.edit == .dropDoubledMark || s.edit == .initialSpelling { rivalEdits.insert(.insertKey) }
    return weigh(
      best { rivalEdits.contains($0.edit) && $0.word != s.word }, abstainBits: TypoCorrector.halfFixRivalAbstainBits)
  }

  /// Xếp hạng gộp [biến thể đã gõ của hai tầng trước + biến thể tầng sâu] (`nil` khi tầng sâu
  /// không thêm chữ nào).
  static func fullRanking(
    rawInput: String,
    method: TypingMethods,
    env: TypingEnvironment,
    leftContext: [String],
    lookup table: TypoCorrector.Lookup,
    original: String,
    previous: [(word: String, edit: KeySpaceCorrector.Edit)],
    typer: KeySpaceCorrector.PrefixTyper? = nil,
    cache: KeySpaceCorrector.VariantCache? = nil
  ) -> TypoCorrector.Result? {
    let deepVariants = KeySpaceCorrector.typedDeepVariants(
      keys: rawInput, method: method, env: env,
      includeAdjacentKey: table.adjacentKeyCorrection, original: original,
      excluding: Set(previous.map(\.word)), typer: typer, cache: cache)
    guard !deepVariants.isEmpty else { return nil }
    var full = TypoCorrector.rank(
      typedVariants: previous + deepVariants, leftContext: leftContext, lookup: table)
    full.originalIsWord = false
    return full
  }
}
