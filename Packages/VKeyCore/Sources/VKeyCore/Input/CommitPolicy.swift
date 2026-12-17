//
//  CommitPolicy.swift
//  VKeyCore
//
//  Luật thuần cho phím kết từ: điều phối đánh giá (`evaluate`), điều kiện tự sửa,
//  sổ lỗi gõ tin cậy, sửa từ có thật theo thói quen, ngữ cảnh "Từ lạ" và ánh xạ
//  `SpellDecision` → `CommitAction`.
//
//  Các phần đã tách theo trách nhiệm:
//  - `CommitPolicy+TieredRanking.swift`: xếp hạng 3 tầng tiến, `resolvingHalfFix`,
//    `uncontestedGuess`, `promotingMarkedOverPhraseRepeat` và các bộ lọc hậu kiểm.
//  - `CommitPolicy+RetroCorrection.swift`: sửa ngược 2 từ theo ngữ cảnh phải.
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

  /// Môi trường gõ lại biến thể phím: tắt chính sách chặn giữa chừng của "Từ lạ".
  static func replayEnvironment(from env: TypingEnvironment) -> TypingEnvironment {
    var replayEnv = env
    replayEnv.unknownSyllablePolicy = .restoreRaw
    return replayEnv
  }

  /// Ứng viên có `TypoCorrector.contextualBits` lớn nhất thoả `predicate` (hoà giữ phần tử đầu —
  /// khớp tuyệt đối `.filter(predicate).max(by: { contextualBits($0) < contextualBits($1) })`,
  /// không cấp phát mảng tạm).
  static func bestContextualCandidate(
    in candidates: [TypoCorrector.Candidate],
    where predicate: (TypoCorrector.Candidate) -> Bool
  ) -> TypoCorrector.Candidate? {
    var best: TypoCorrector.Candidate?
    var bestBits = -Double.infinity
    for c in candidates where predicate(c) {
      let bits = TypoCorrector.contextualBits(c)
      if best == nil || bestBits < bits {
        best = c
        bestBits = bits
      }
    }
    return best
  }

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
    let typoAllowed = allowsTypoCorrection(
      rawInput: rawInput, method: method, suppressed: typoSuppressed, exceptions: exceptions())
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

    let ranking = typoRanking(
      rawInput: rawInput, method: method, env: env, leftContext: leftContext,
      lookup: { table.value() })
    let typo: TypoContext? = typoAllowed
      ? TypoContext(
        correction: ranking.value,
        withoutDeepTier: typoRanking(
          rawInput: rawInput, method: method, env: env, leftContext: leftContext,
          lookup: { table.value() }, includeDeepTier: false).value)
      : nil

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

  /// Chữ sửa theo cặp tin cậy của sổ lỗi gõ (chữ thường; `CommitPolicy.action` khớp hoa/thường
  /// một lần duy nhất), hoặc `nil`. Cổng: bật kiểm chính tả, tự sửa và tự áp, phím thô không phải
  /// từ tiếng Anh; bên gọi đã kiểm tự sửa được phép (`allowsTypoCorrection`) và chữ đang gõ không có thật.
  static func trustedCorrection(
    rawInput: String,
    lookup: TypoCorrector.Lookup,
    config: SpellDecisionConfig,
    isEnglishWord: (String) -> Bool
  ) -> String? {
    guard !lookup.trustedTypos.isEmpty,
          config.spellCheckEnabled, config.autoTypoCorrection, config.autoApplyTypoCorrection,
          let word = lookup.trustedTypos.word(forRawKeys: rawInput),
          !isEnglishWord(rawInput.lowercased())
    else { return nil }
    return word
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
    guard config.spellCheckEnabled, config.autoTypoCorrection, config.autoApplyTypoCorrection,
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
