//
//  CommitPolicy.swift
//  VKeyCore
//

import Foundation

/// Hành động thực thi ở phím kết từ, sau khi ánh xạ `SpellDecision` + chính sách "Từ lạ".
public enum CommitAction: Equatable {
  /// Không đụng tới chữ trên màn hình.
  case none
  /// Gõ lại chuỗi phím thô (đường `.restoreRawEnglish`).
  case restoreRaw(String)
  /// Thay chữ bằng một từ khác (đường `.suggest` / tự sửa từ lạ), đã khớp hoa/thường.
  case replace(String)
  /// Giữ chữ, báo HUD gợi ý (chế độ "Chỉ báo").
  case notify(word: String, suggestions: [String])
}

/// Luật thuần cho phím kết từ: ai được tự sửa, xếp hạng ứng viên, và ánh xạ quyết định →
/// hành động. Mọi cài đặt đi vào qua tham số (bên app đọc `Defaults`).
public enum CommitPolicy {
  /// Quyết định + hành động cho từ đang gõ nếu xuống từ lúc này.
  public typealias Evaluation = (decision: SpellDecision, action: CommitAction, needsRecovery: Bool)

  /// Xét từ đang gõ trong `word` như thể xuống từ lúc này; `nil` khi không xét (rỗng, người
  /// gõ đã chạm phím "giữ nguyên từ" — `WordBuffer.keepsAsTyped`, hoặc màn hình đã là phím thô
  /// mà không có lỗi gõ lặp phím để sửa). Không có hiệu ứng phụ.
  /// Bên gọi tự kiểm công tắc "Kiểm tra chính tả" trước. Cài đặt đọc lười qua closure:
  /// `config` chỉ khi cần quyết định, `exceptions` chỉ khi đúng hình dạng tự sửa, `lookup`
  /// chỉ khi thật sự xếp hạng ứng viên. Kiểu gõ trong cấu hình luôn lấy theo `method`
  /// (kiểu gõ của bộ xử lý đang gõ ra phím thô này).
  public static func evaluate(
    word: WordBuffer,
    method: TypingMethods,
    env: TypingEnvironment,
    leftContext: [String],
    typoSuppressed: Bool,
    engine: SpellDecisionEngine,
    config configSnapshot: @autoclosure () -> SpellDecisionConfig,
    exceptions: @autoclosure () -> Set<String>,
    lookup: @escaping () -> TypoCorrector.Lookup,
    autoApplySuggestion: () -> Bool,
    isEnglishWord: (String) -> Bool
  ) -> Evaluation? {
    let rawInput = String(word.keys)
    let current = word.transformed
    // Người gõ đã chạm phím "giữ nguyên từ": không xét gì cả.
    guard !rawInput.isEmpty, !current.isEmpty, !word.keepsAsTyped else {
      return nil
    }
    func config() -> SpellDecisionConfig {
      var cfg = configSnapshot()
      cfg.typingMethod = method
      return cfg
    }
    // Một bảng tra cho cả xếp hạng lẫn tiền kiểm sửa từ có thật (dựng lười).
    let table = LazyBox(lookup)
    let ranking = typoRanking(
      rawInput: rawInput, method: method, env: env, leftContext: leftContext,
      lookup: { table.value() })
    let rankingWithoutDeepTier = typoRanking(
      rawInput: rawInput, method: method, env: env, leftContext: leftContext,
      lookup: { table.value() }, includeDeepTier: false)
    let typoAllowed = allowsTypoCorrection(
      rawInput: rawInput, method: method, suppressed: typoSuppressed, exceptions: exceptions())
    let typo = typoAllowed
      ? TypoContext(correction: ranking.value, withoutDeepTier: rankingWithoutDeepTier.value) : nil
    func mapped(_ decision: SpellDecision) -> CommitAction {
      action(
        for: decision, rawInput: rawInput, current: current, policy: env.unknownSyllablePolicy,
        autoApplySuggestion: autoApplySuggestion, isEnglishWord: isEnglishWord)
    }

    // Cặp phím thô → chữ người gõ đã xác nhận nhiều lần (sổ lỗi gõ cá nhân): tin ngay, khỏi
    // xếp hạng — chỉ khi chữ đang gõ không có thật (kiểm rẻ trước khi dựng bảng tra).
    if typoAllowed, !env.isRealSyllable(current.nfcDictionaryToken),
       let trusted = trustedCorrection(
         rawInput: rawInput, lookup: table.value(), config: config(), isEnglishWord: isEnglishWord)
    {
      let fixed = SpellDecision.correctTypo(trusted)
      let needsRecovery = word.wordState.needsRecovery(options: env.options) || word.stopProcessing
      return (fixed, mapped(fixed), needsRecovery)
    }

    if current == rawInput {
      // Màn hình đã là phím thô; xét sửa "an toàn": gõ lặp phím (`thhanhf` → "thành"), phụ âm
      // đầu sai luật (`kais`), hoặc — khi có ngữ cảnh tiếng Việt bên trái — quên phím dấu /
      // phím kề khớp cụm. Không có khả năng nào thì khỏi xếp hạng (mọi từ tiếng Anh / mã lạ
      // đều qua đây).
      let rawChars = Array(rawInput)
      if typo != nil,
         KeySpaceCorrector.hasRepeatedKey(rawChars, markKeys: KeySpaceCorrector.markKeys(for: method))
           || KeySpaceCorrector.initialSpellingVariant(of: rawChars) != nil
           || !leftContext.isEmpty,
         let decision = engine.unchangedRawTypoDecision(
           rawInput: rawInput, config: config(), typo: typo,
           firstLetterUserCapitalized: firstLetterUserCapitalized(
             rawInput: rawInput, autoCapitalized: word.firstLetterAutoCapitalized))
      {
        return (decision, mapped(decision), true)
      }
      // Chữ có thật không dấu nhưng hiếm và lạc cụm, còn cụm thói quen chỉ khác một phím:
      // tiền kiểm rẻ (`habitualNextWords`) chặn ngay khi không có thói quen.
      if typo != nil, !word.stopProcessing,
         env.isRealSyllable(current.nfcDictionaryToken),
         let fixedWord = realWordHabitCorrection(
           rawInput: rawInput, current: current, leftContext: leftContext,
           firstLetterAutoCapitalized: word.firstLetterAutoCapitalized, config: config(),
           ranking: ranking, lookup: { table.value() }, isEnglishWord: isEnglishWord)
      {
        let fixed = SpellDecision.correctTypo(fixedWord)
        return (fixed, mapped(fixed), false)
      }
      return nil
    }

    let needsRecovery = word.wordState.needsRecovery(options: env.options)
      || word.stopProcessing
    let decision = engine.evaluate(
      rawInput: rawInput,
      transformed: current,
      needsRecovery: needsRecovery,
      config: config(),
      unknownSyllable: unknownSyllableContext(
        env: env, firstLetterAutoCapitalized: word.firstLetterAutoCapitalized,
        ranking: ranking, allowAutoCorrect: typoAllowed, rawInput: rawInput, method: method),
      typo: typo
    )
    var commitAction = mapped(decision)
    // Từ vừa ⌫ hoàn tác: người gõ đã chọn giữ đúng chữ này — chính sách "Từ lạ" không
    // được đổi nó sang phím thô.
    if typoSuppressed, case .unknownVietnamese = decision, case .restoreRaw = commitAction {
      commitAction = .none
    }
    if case .keepVietnamese = decision, commitAction == .none, typo != nil, !needsRecovery,
       let fixedWord = realWordHabitCorrection(
         rawInput: rawInput, current: current, leftContext: leftContext,
         firstLetterAutoCapitalized: word.firstLetterAutoCapitalized, config: config(),
         ranking: ranking, lookup: { table.value() }, isEnglishWord: isEnglishWord)
    {
      let fixed = SpellDecision.correctTypo(fixedWord)
      return (fixed, mapped(fixed), needsRecovery)
    }
    return (decision, commitAction, needsRecovery)
  }

  /// Chữ sửa theo cặp tin cậy của sổ lỗi gõ (giữ hoa / thường của phím thô), hoặc `nil`. Cổng:
  /// bật tự sửa và tự áp, phím thô không phải từ tiếng Anh; bên gọi đã kiểm tự sửa được phép
  /// (`allowsTypoCorrection`) và chữ đang gõ không có thật.
  static func trustedCorrection(
    rawInput: String,
    lookup: TypoCorrector.Lookup,
    config: SpellDecisionConfig,
    isEnglishWord: (String) -> Bool
  ) -> String? {
    guard !lookup.trustedTypos.isEmpty, config.autoTypoCorrection, config.autoApplyTypoCorrection,
          let word = lookup.trustedTypos.word(forRawKeys: rawInput),
          !isEnglishWord(rawInput.lowercased())
    else { return nil }
    return MacroExpander.matchCase(of: rawInput, to: word)
  }

  /// Chữ có thật nhưng lạc cụm, còn cụm người dùng hay gõ chỉ khác một phím (`tương` +
  /// `tuwju` "tựu" → "tự"): chữ sửa (chữ thường), hoặc `nil`. Cổng: tự sửa khi xuống từ đang
  /// bật, có ngữ cảnh trái, chữ đầu không do người gõ viết hoa (tên riêng), phím thô / chữ
  /// không phải từ tiếng Anh; phần còn lại xem `TypoCorrector.realWordPhraseCorrection`.
  /// Tiền kiểm rẻ (từ trước có cụm thói quen gần chữ gõ ra không) chạy trước khi xếp hạng.
  static func realWordHabitCorrection(
    rawInput: String,
    current: String,
    leftContext: [String],
    firstLetterAutoCapitalized: Bool,
    config cfg: @autoclosure () -> SpellDecisionConfig,
    ranking: LazyBox<TypoCorrector.Result>,
    lookup: () -> TypoCorrector.Lookup,
    isEnglishWord: (String) -> Bool
  ) -> String? {
    guard let prev = leftContext.last?.nfcLowercased,
          !firstLetterUserCapitalized(rawInput: rawInput, autoCapitalized: firstLetterAutoCapitalized)
    else { return nil }
    let table = lookup()
    guard table.realWordHabitCorrection, table.personal.habitualNextWords(after: prev) != nil else { return nil }
    let config = cfg()
    guard config.autoTypoCorrection, config.autoApplyTypoCorrection,
          !isEnglishWord(rawInput.lowercased()), !isEnglishWord(current.lowercased())
    else { return nil }
    return TypoCorrector.realWordPhraseCorrection(
      original: current, ranked: { ranking.value() }, leftContext: leftContext, lookup: table)?.word
  }

  /// Hình dạng phím thô được phép tự sửa: ≥ 3 phím; Telex chỉ chữ cái, VNI chữ cái + số;
  /// không camelCase (chỉ cho chữ thường, VIẾT HOA hết, hoặc Hoa đầu).
  public static func isTypoCorrectionShape(_ raw: String, method: TypingMethods) -> Bool {
    guard raw.count >= 3 else { return false }
    let allowed: (Character) -> Bool = method == .VNI
      ? { $0.isLetter || $0.isASCII && $0.isNumber }
      : { $0.isLetter }
    guard raw.allSatisfy(allowed) else { return false }
    let letters = raw.filter(\.isLetter)
    let restLower = letters.dropFirst().allSatisfy { !$0.isUppercase }
    let allUpper = letters.allSatisfy { !$0.isLowercase }
    return restLower || allUpper
  }

  /// Từ đang gõ có được tự sửa không: không vừa ⌫ hoàn tác, đúng hình dạng, và phím thô
  /// (chữ thường) không nằm trong danh sách "Chữ không tự sửa".
  public static func allowsTypoCorrection(
    rawInput: String,
    method: TypingMethods,
    suppressed: Bool,
    exceptions: @autoclosure () -> Set<String>
  ) -> Bool {
    !suppressed
      && isTypoCorrectionShape(rawInput, method: method)
      && !exceptions().contains(rawInput.lowercased())
  }

  /// Chữ hoa đầu do người gõ (Shift/CapsLock), không phải tự viết hoa đầu câu, và từ
  /// không VIẾT HOA hết.
  public static func firstLetterUserCapitalized(rawInput: String, autoCapitalized: Bool) -> Bool {
    (rawInput.first?.isUppercase ?? false)
      && !autoCapitalized
      && !rawInput.allSatisfy { !$0.isLowercase }
  }

  /// Gợi ý Levenshtein đủ chắc để tự thay: điểm ≥ 0.88 VÀ hơn hạng 2 rõ ràng. Nhiều từ cùng
  /// dạng bỏ dấu (`mẳ` → ma/mà/má/mã/mạ cùng 1.0) thì không đoán.
  public static func uniqueConfidentSuggestion(_ suggestions: [SuggestionCandidate]) -> SuggestionCandidate? {
    guard let top = suggestions.first, top.score >= 0.88 else { return nil }
    if suggestions.count >= 2, top.score - suggestions[1].score < 0.05 { return nil }
    return top
  }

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
      // Gõ lại biến thể phím không được bị chặn giữa chừng bởi chính sách "Từ lạ".
      var replayEnv = env
      replayEnv.unknownSyllablePolicy = .restoreRaw
      let table = lookup()
      // Một bộ gõ theo tiền tố cho cả ba tầng (biến thể nào cũng chung tiền tố với phím thô).
      let typer = KeySpaceCorrector.PrefixTyper(Array(rawInput), method: method, env: replayEnv)
      let (basicVariants, original) = KeySpaceCorrector.typedVariantsWithOriginal(
        keys: rawInput, method: method, env: replayEnv, typer: typer)
      let ranked = tieredRanking(
        rawInput: rawInput, method: method, replayEnv: replayEnv, leftContext: leftContext,
        table: table, typer: typer, basicVariants: basicVariants, original: original,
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
      guard includeDeepTier, basic.isConfident, let s = basic.best,
            s.edit.isRepeatedKey || s.edit == .dropDoubledMark,
            let full = fullRanking(
              rawInput: rawInput, method: method, env: replayEnv, leftContext: [], lookup: table,
              original: original, previous: basicVariants, typer: typer),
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
           table: table, typer: typer, basicVariants: basicVariants, original: original) {
        return r
      }
      return basic
    }
    let (extendedVariants, _) = KeySpaceCorrector.typedVariantsWithOriginal(
      keys: rawInput, method: method, env: replayEnv, extended: true,
      includeAdjacentKey: table.adjacentKeyCorrection, reusingBasic: basicVariants,
      knownOriginal: original, typer: typer)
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
        lookup: table, original: original, previous: extendedVariants, typer: typer)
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
           || t.corpusCollocation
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
      if s.edit == .dropDoubledMark || s.edit.isRepeatedKey, !s.hasContextEvidence, !s.opensPhrase,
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
    basicVariants: [(word: String, edit: KeySpaceCorrector.Edit)], original: String
  ) -> TypoCorrector.Result? {
    let (extendedVariants, _) = KeySpaceCorrector.typedVariantsWithOriginal(
      keys: rawInput, method: method, env: replayEnv, extended: true,
      includeAdjacentKey: table.adjacentKeyCorrection, reusingBasic: basicVariants,
      knownOriginal: original, typer: typer)
    guard let full = fullRanking(
      rawInput: rawInput, method: method, env: replayEnv, leftContext: leftContext,
      lookup: table, original: original, previous: extendedVariants, typer: typer),
      let t = full.candidates
        .filter({ $0.hasContextEvidence && TypoCorrector.addsOnlyMarks($0.word, to: s.word) })
        .max(by: { TypoCorrector.contextualBits($0) < TypoCorrector.contextualBits($1) })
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
      halfFixes.contains { $0.nfcLowercased.vietnameseFolded == top.word.vietnameseFolded }
    } == true
    if staged.isConfident, let s = staged.best, s.word != full.best?.word, s.isAutoApplicable {
      return nil
    }
    let lowered = rawInput.lowercased()
    guard lowered.contains(where: { "aeiouy".contains($0) })
            || method == .VNI && lowered.contains(where: { "123456789".contains($0) }),
          !env.isRealSyllable(original.nfcDictionaryToken),
          !KeySpaceCorrector.looksLikeAbbreviation(rawInput, method: method),
          let u = TypoCorrector.markingUncontested(
            full, allowsRepeatPlus: repeatPlusAllowed, original: original),
          let top = u.best,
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
    let repeated = s.edit.isRepeatedKey || s.edit == .dropDoubledMark
    guard repeated || s.edit == .initialSpelling else { return nil }
    let sBits = TypoCorrector.contextualBits(s)
    func best(_ isRival: (TypoCorrector.Candidate) -> Bool) -> TypoCorrector.Candidate? {
      full.candidates.filter(isRival)
        .max(by: { TypoCorrector.contextualBits($0) < TypoCorrector.contextualBits($1) })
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
    typer: KeySpaceCorrector.PrefixTyper? = nil
  ) -> TypoCorrector.Result? {
    let deepVariants = KeySpaceCorrector.typedDeepVariants(
      keys: rawInput, method: method, env: env,
      includeAdjacentKey: table.adjacentKeyCorrection, original: original,
      excluding: Set(previous.map(\.word)), typer: typer)
    guard !deepVariants.isEmpty else { return nil }
    var full = TypoCorrector.rank(
      typedVariants: previous + deepVariants, leftContext: leftContext, lookup: table)
    full.originalIsWord = false
    return full
  }

  /// Sửa ngược theo cụm: từ trước (`previous`, đã xuống bằng Space, KHÔNG phải âm tiết có
  /// thật, hoặc là chữ vkey vừa tự sửa từ phím thô không có thật — `autoCorrected`) được thay
  /// bằng một cách sửa của nó khi cách sửa đó cùng cụm với `current` — chữ cuối của từ đang
  /// xuống ngay sau nó. Trả chữ thay (đã khớp hoa/thường theo chữ trên màn hình), `nil` khi
  /// không sửa.
  ///
  /// Chỉ sửa khi đủ mọi điều kiện: kiểm chính tả và tự sửa khi xuống từ đang bật; phím thô
  /// của từ trước đúng hình dạng tự sửa, không nằm trong "Chữ không tự sửa", không phải từ
  /// tiếng Anh, chữ đầu không do người gõ viết hoa (tên riêng); chữ gõ ra từ phím thô đó không
  /// phải âm tiết thật; `current` là âm tiết của từ điển tự sửa; và xếp hạng với từ sau làm
  /// ngữ cảnh phải (`TypoCorrector.rank(rightContext:)`) chắc chắn, ứng viên đầu cùng cụm với
  /// từ sau — hoặc ứng viên đầu là sửa phỏng đoán không có đối thủ (`uncontestedGuess`, thường
  /// là chữ đầu câu: `cos` + `nhaf` → "có nhà"). Điều kiện gửi (không `axDirect`, không terminal, cùng app, ngữ cảnh chưa bị cắt)
  /// do bên gọi kiểm.
  public static func retroCorrection(
    previous: LeftContext.PreviousWord,
    current: String,
    method: TypingMethods,
    env: TypingEnvironment,
    config: SpellDecisionConfig,
    exceptions: @autoclosure () -> Set<String>,
    lookup: () -> TypoCorrector.Lookup,
    isEnglishWord: (String) -> Bool
  ) -> String? {
    let raw = previous.rawKeys
    guard config.spellCheckEnabled, config.autoTypoCorrection, config.autoApplyTypoCorrection,
          allowsTypoCorrection(rawInput: raw, method: method, suppressed: false, exceptions: exceptions()),
          !firstLetterUserCapitalized(
            rawInput: raw, autoCapitalized: previous.firstLetterAutoCapitalized),
          !isEnglishWord(raw.lowercased()),
          // Chữ vkey tự sửa ra ("mayy" → "may") trùng từ tiếng Anh thì không phải người gõ chữ
          // tiếng Anh: vẫn được xét lại ("mayy bay" → "máy bay").
          previous.autoCorrected || !isEnglishWord(previous.shown.lowercased())
    else { return nil }
    var replayEnv = env
    replayEnv.unknownSyllablePolicy = .restoreRaw
    let typer = KeySpaceCorrector.PrefixTyper(Array(raw), method: method, env: replayEnv)
    let typed = typer.original
    // Chữ trên màn hình có thật chỉ được xét lại khi đó là chữ vkey vừa tự sửa.
    guard !env.isRealSyllable(typed.nfcDictionaryToken),
          previous.autoCorrected || !env.isRealSyllable(previous.shown.nfcDictionaryToken)
    else { return nil }
    let table = lookup()
    let next = current.nfcDictionaryToken
    guard !next.isEmpty, table.frequency(next) > 0 else { return nil }
    // Cả ba tầng biến thể (cơ bản, mở rộng, sâu): từ sau đã gõ là bằng chứng cụm.
    let (variants, _) = KeySpaceCorrector.typedVariantsWithOriginal(
      keys: raw, method: method, env: replayEnv, extended: true,
      includeAdjacentKey: table.adjacentKeyCorrection, knownOriginal: typed, typer: typer)
    let deepVariants = KeySpaceCorrector.typedDeepVariants(
      keys: raw, method: method, env: replayEnv, includeAdjacentKey: table.adjacentKeyCorrection,
      original: typed, excluding: Set(variants.map(\.word)), typer: typer)
    var ranked = TypoCorrector.rank(
      typedVariants: variants + deepVariants, leftContext: previous.contextBefore,
      rightContext: next, lookup: table)
    ranked.originalIsWord = table.frequency(typed.nfcLowercased) > TypoCorrector.floorFrequency
    guard !ranked.originalIsWord else { return nil }
    // Cùng cụm với từ sau; hoặc sửa phỏng đoán không có đối thủ (`uncontestedGuess`), thường là
    // chữ đầu câu mà lúc xuống từ chưa có ngữ cảnh để xét. Cũng xét lại chữ vkey đã tự sửa:
    // sửa rẻ lúc xuống từ có khi sai (`kamf` → "càm", rồi `owr` → "làm ở"); chặn nhánh này cho
    // chữ đã tự sửa thì câu thật mất 2 ca đúng, không cứu ca nào (GĐ8).
    var accepted: TypoCorrector.Candidate?
    if ranked.isConfident, let best = ranked.best, best.context >= .bigram {
      accepted = best
    } else {
      accepted = uncontestedGuess(
        ranked, staged: .empty, rawInput: raw, method: method, env: replayEnv, original: typed,
        halfFixes: variants.filter { $0.edit.isRepeatedKey }.map(\.word))?.best
      // Lỗi kép không đối thủ trùng chữ vkey đã tự sửa lúc xuống từ (cùng luật, chưa có từ sau):
      // không phải cách sửa mới, coi như chưa nhận gì để các luật xét lại dưới đây còn đổi được
      // (`moiss` → "mọi", rồi `bieets`: "mới biết"; VNI `caa` → "cả", rồi `cua3`: "cha của") (GĐ21).
      if let a = accepted, a.edit == .repeatPlus, a.word == previous.shown.nfcLowercased {
        accepted = nil
      }
    }
    // Sửa ngược trên chữ thô chọn được cụm từ điển, nhưng một ứng viên khác hợp ngữ cảnh hai bên
    // hơn hẳn nhờ gắn với chính hai từ bên cạnh (không chỉ nhờ phổ biến): lấy ứng viên đó. Cụm
    // "cao thành" không thắng "vào thành" sau "nhồi đập"; "con người" không thắng "cho người" sau
    // "lây bệnh" (`TypoCorrector.retroRivalBits`, GĐ13). Chữ vkey đã tự sửa có luật riêng ngay dưới.
    var rivalOverride = false
    var recheckOverride = false
    if !previous.autoCorrected, let a = accepted, a.context >= .bigram,
       !KeySpaceCorrector.looksLikeTeenCodeK(raw, method: method),
       let rival = ranked.candidates
         .filter({
           $0.word != a.word && $0.word != typed.nfcLowercased
             && TypoCorrector.contextualBits($0) - TypoCorrector.contextualBits(a)
               >= TypoCorrector.retroRivalBits
             && $0.pairScore - a.pairScore >= TypoCorrector.retroRivalPairBits
         })
         .max(by: { TypoCorrector.contextualBits($0) < TypoCorrector.contextualBits($1) }) {
      accepted = rival
      rivalOverride = true
    }
    // Chữ vkey đã tự sửa lúc xuống từ mà, xét cả từ trước lẫn từ sau, vẫn hợp ngữ cảnh hơn hẳn cách
    // sửa ngược (`TypoCorrector.contextualBits`, tổng độ gắn hai bên): giữ nguyên. Cụm từ điển của
    // cách sửa kia không đủ thắng một kết hợp quen mạnh (`cuua` → "của", rồi `tooi`: "của tôi",
    // không phải "vua tôi"; `chhi` → "chỉ", rồi `ddwowcj`: "chỉ được", không phải "cho được").
    // Chữ đã sửa trọn (không chỉ bỏ phím lặp hay nửa cặp dấu mũ) cần hơn ít hơn
    // (`TypoCorrector.retroKeepFullCorrectionBits`): "của mình" không thành "cha mình", "này không"
    // không thành "hay không" (GĐ18).
    if let a = accepted, previous.autoCorrected,
       let shownCandidate = ranked.candidates.first(where: { $0.word == previous.shown.nfcLowercased }),
       TypoCorrector.contextualBits(shownCandidate) - TypoCorrector.contextualBits(a)
         >= ((shownCandidate.edit.isRepeatedKey || shownCandidate.edit == .dropDoubledMark)
               ? TypoCorrector.retroKeepCorrectionBits : TypoCorrector.retroKeepFullCorrectionBits) {
      accepted = nil
    } else if accepted == nil, previous.autoCorrected,
              let half = ranked.candidates.first(where: { $0.word == previous.shown.nfcLowercased }),
              half.edit.isRepeatedKey || half.edit == .dropDoubledMark,
              let marked = ranked.candidates
                .filter({ TypoCorrector.addsOnlyMarks($0.word, to: half.word) })
                .max(by: { TypoCorrector.contextualBits($0) < TypoCorrector.contextualBits($1) }),
              TypoCorrector.contextualBits(marked) - TypoCorrector.contextualBits(half)
                >= TypoCorrector.retroHalfFixUpgradeBits {
      // Lúc xuống từ vkey đã sửa một nửa lỗi kép (bỏ phím lặp: `chhi` → "chi") vì chưa biết từ sau;
      // từ sau cho thấy bản thêm dấu của đúng chữ đó hợp ngữ cảnh hai bên hơn hẳn ("chỉ" + "nhà"):
      // thay, dù không thành cụm từ điển (`nhuwnng` rồi `tay` → "những tay").
      accepted = marked
    } else if accepted == nil, previous.autoCorrected,
              !KeySpaceCorrector.looksLikeTeenCodeK(raw, method: method),
              let shownCandidate = ranked.candidates.first(where: { $0.word == previous.shown.nfcLowercased }),
              let better = ranked.candidates
                .filter({ c in
                  c.word != shownCandidate.word && c.word != typed.nfcLowercased
                    && !(shownCandidate.edit.isRepeatedKey && c.edit.isDoubleFix)
                    && !(shownCandidate.edit == .dropDoubledMark && c.edit.isDoubleFix)
                })
                .max(by: { TypoCorrector.contextualBits($0) < TypoCorrector.contextualBits($1) }),
              TypoCorrector.contextualBits(better) - TypoCorrector.contextualBits(shownCandidate)
                >= TypoCorrector.retroRecheckBits
                || (TypoCorrector.contextualBits(better) - TypoCorrector.contextualBits(shownCandidate)
                      >= TypoCorrector.retroRecheckLowBits
                    && better.pairScore - shownCandidate.pairScore >= TypoCorrector.retroRecheckPairBits) {
      // Chữ vkey đã tự sửa lúc xuống từ (chưa biết từ sau) mà, có từ sau, một ứng viên khác hợp ngữ
      // cảnh hai bên hơn hẳn: thay, dù không thành cụm (`laixx` → "lại", rồi `suaats`: "lãi suất").
      // Chiều ngược của luật giữ ở trên. Bỏ phím lặp thì không đổi sang một sửa phải thêm bước nữa
      // (`chho` → "cho", rồi `trar`: không thành "chi trả") (`TypoCorrector.retroRecheckBits`, GĐ14).
      // Hơn ít (≥ `retroRecheckLowBits`) cũng thay khi riêng độ gắn hai bên hơn ≥
      // `retroRecheckPairBits` (`lamff` → "là", rồi `cachs`: "làm cách"). Ở cả hai nấc, bỏ dấu đôi
      // (`saao` → "sao") cũng không đổi sang một sửa thêm bước (ở nấc 4 bit không đổi kết quả đúng / sai ca đo nào)
      // (GĐ15).
      accepted = better
      recheckOverride = true
    }
    // Chữ vkey chỉ bỏ phím lặp hay nửa cặp dấu mũ lúc xuống từ (`hhi` → "hi", `gaa` → "ga") mà cách đọc "gõ lặp +
    // sót chữ" (`repeatInsert`) hợp ngữ cảnh hai bên hơn rất nhiều, không kém về độ gắn hai bên:
    // thay ("hai năm", "trong một", "gia đình"). Luật xét lại ở trên không đổi bỏ phím lặp sang một
    // sửa thêm bước; ngưỡng ở đây cao hơn hẳn (`TypoCorrector.retroRepeatInsertBits`, GĐ18).
    if accepted == nil, previous.autoCorrected,
       !KeySpaceCorrector.looksLikeTeenCodeK(raw, method: method),
       let shownCandidate = ranked.candidates.first(where: { $0.word == previous.shown.nfcLowercased }),
       shownCandidate.edit.isRepeatedKey || shownCandidate.edit == .dropDoubledMark,
       let insert = ranked.candidates
         .filter({ $0.edit == .repeatInsert && $0.word != typed.nfcLowercased })
         .max(by: { TypoCorrector.contextualBits($0) < TypoCorrector.contextualBits($1) }),
       TypoCorrector.contextualBits(insert) - TypoCorrector.contextualBits(shownCandidate)
         >= TypoCorrector.retroRepeatInsertBits,
       insert.pairScore - shownCandidate.pairScore >= TypoCorrector.retroRepeatInsertPairBits {
      accepted = insert
      recheckOverride = true
    }
    guard let best = accepted, best.word != typed.nfcLowercased,
          best.word != previous.shown.nfcLowercased,
          // Tiếng lóng đuôi `k` (`hok`, `bik`): sửa ngược theo một sửa phỏng đoán chỉ khi cách sửa
          // cùng cụm với từ sau (`chok` + `anh` → "cho anh"), không theo sửa không có đối thủ.
          // Chặn cả nhánh cụm thì câu thật mất thêm 2 ca đúng mà dò 324 tổ hợp teen-code + từ
          // sau (`em hok có`, `tôi thik lắm`…) không tổ hợp nào bị đổi (GĐ10). Ứng viên thắng cụm
          // nhờ độ gắn hai bên (`rivalOverride`), hay thắng chữ đã tự sửa (`recheckOverride`), đã đủ
          // bằng chứng ngữ cảnh.
          rivalOverride || recheckOverride || best.context >= .bigram || allowsTeenCodeKFix(best, rawInput: raw, method: method)
    else { return nil }
    return MacroExpander.matchCase(of: previous.shown, to: best.word)
  }

  /// Dữ liệu nhánh "Từ lạ" cho `SpellDecisionEngine.evaluate`, dùng chung bảng xếp hạng lười.
  public static func unknownSyllableContext(
    env: TypingEnvironment,
    firstLetterAutoCapitalized: Bool,
    ranking: LazyBox<TypoCorrector.Result>,
    allowAutoCorrect: Bool,
    rawInput: String,
    method: TypingMethods
  ) -> UnknownSyllableContext {
    UnknownSyllableContext(
      isRealSyllable: env.isRealSyllable,
      firstLetterAutoCapitalized: firstLetterAutoCapitalized,
      suggestions: { Array(ranking.value().words.prefix(3)) },
      // Chính sách "Tự sửa" của từ lạ: một ứng viên duy nhất của tầng cơ bản (luật cũ), hoặc
      // sửa an toàn (lặp phím, phụ âm đầu, phỏng đoán khớp cụm) đã xếp hạng chắc chắn. Bỏ /
      // đảo phím khác khi có nhiều ứng viên thì không đoán.
      suggestionsAreConfident: {
        guard allowAutoCorrect else { return false }
        let r = ranking.value()
        // Tiếng lóng đuôi `k` chỉ nhận sửa tất định, kể cả khi chỉ có một ứng viên.
        guard let best = r.best, allowsTeenCodeKFix(best, rawInput: rawInput, method: method)
        else { return false }
        return (r.candidates.count == 1 && !best.edit.requiresContext)
          || (r.isConfident && best.isAutoApplicable)
      }
    )
  }

  /// Ánh xạ quyết định → hành động. Với `.unknownVietnamese`:
  /// - `restoreRaw`, `blockWhileTyping` (xuống từ mà chưa thành âm tiết thật): trả phím thô;
  /// - `autoCorrect`: gợi ý đầu đã xếp hạng chắc chắn (`confident`), chữ đã lên dấu, phím
  ///   thô không phải từ tiếng Anh đã biết → thay bằng gợi ý (giữ hoa/thường); không thì
  ///   trả phím thô;
  /// - `notifyOnly`: giữ chữ, báo HUD với tối đa 3 gợi ý.
  ///
  /// `autoApplySuggestion` (cài đặt "Tự áp gợi ý độ tin cậy cao") chỉ đọc ở nhánh `.suggest`,
  /// `isEnglishWord` chỉ gọi ở nhánh tự sửa từ lạ.
  public static func action(
    for decision: SpellDecision,
    rawInput: String,
    current: String,
    policy: UnknownSyllablePolicy,
    autoApplySuggestion: () -> Bool,
    isEnglishWord: (String) -> Bool
  ) -> CommitAction {
    switch decision {
    case .keepVietnamese, .keepRaw:
      return .none

    case .restoreRawEnglish(let restoredWord):
      return current == restoredWord ? .none : .restoreRaw(restoredWord)

    case .suggest(let suggestions):
      guard autoApplySuggestion(),
            let top = uniqueConfidentSuggestion(suggestions)
      else {
        return .none
      }
      return .replace(MacroExpander.matchCase(of: current, to: top.word))

    case .correctTypo(let word):
      return .replace(MacroExpander.matchCase(of: current, to: word))

    case .unknownVietnamese(let suggestions, let confident):
      switch policy {
      case .restoreRaw, .blockWhileTyping:
        return .restoreRaw(rawInput)
      case .autoCorrect:
        if confident, let only = suggestions.first,
           VietnameseText.hasDiacritic(current),
           !isEnglishWord(rawInput)
        {
          return .replace(MacroExpander.matchCase(of: current, to: only))
        }
        return .restoreRaw(rawInput)
      case .notifyOnly:
        return .notify(word: current, suggestions: Array(suggestions.prefix(3)))
      }
    }
  }

  /// Hành động là một lần TỰ SỬA (thay chữ ở nhánh từ lạ / gõ lặp phím) — tính cho thống
  /// kê, nhật ký và ⌫ hoàn tác.
  public static func isTypoCorrection(decision: SpellDecision, action: CommitAction) -> Bool {
    guard case .replace = action else { return false }
    switch decision {
    case .unknownVietnamese, .correctTypo: return true
    default: return false
    }
  }

  /// Chữ thay thế của `.replace`; `nil` với hành động khác.
  public static func replacedWord(_ action: CommitAction) -> String? {
    if case .replace(let word) = action { return word }
    return nil
  }
}
