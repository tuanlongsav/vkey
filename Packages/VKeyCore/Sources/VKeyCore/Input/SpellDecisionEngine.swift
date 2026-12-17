//
//  SpellDecisionEngine.swift
//  vkey
//
//  Decides whether a committed word should stay Vietnamese, be restored
//  to the raw English keys, or surface suggestions.
//

import Foundation

// MARK: - Spell decision types

/// A spelling suggestion with a confidence score in [0, 1].
public struct SuggestionCandidate: Equatable {
  public let word: String
  public let score: Double

  public init(word: String, score: Double) {
    self.word = word
    self.score = score
  }
}

/// The decision the spell engine returns after evaluating a committed word.
public enum SpellDecision: Equatable {
  case keepVietnamese
  case restoreRawEnglish(String)
  case keepRaw
  case suggest([SuggestionCandidate])
  /// "Từ lạ": chữ có dấu, một âm tiết sạch, nhưng không phải âm tiết tiếng Việt thật.
  /// `suggestions`: âm tiết thật cách một bước phím (tối đa 3). Hành động tuỳ
  /// `UnknownSyllablePolicy` — `InputProcessor` ánh xạ. `confident`: gợi ý đầu đủ chắc để
  /// chế độ "Tự sửa" thay luôn (xếp hạng `TypoCorrector`).
  case unknownVietnamese(suggestions: [String], confident: Bool = false)
  /// Gõ thừa / lặp phím (`khoongg`, `thhanhf`): thay bằng âm tiết thật đã xếp hạng chắc chắn
  /// (chữ thường; `InputProcessor` khớp hoa/thường).
  case correctTypo(String)
}

/// Đầu vào cho tự sửa gõ thừa / lặp phím. Không truyền (`nil`) → `evaluate` không bao giờ
/// trả `.correctTypo` (hành vi cũ). `correction` chỉ được gọi khi cần, có thể nhiều lần
/// (bên gọi nên nhớ kết quả).
public struct TypoContext {
  public var correction: () -> TypoCorrector.Result
  /// Xếp hạng không có tầng sâu, cho chữ tiếng Anh: chúng chỉ được nhận sửa `insertMark` (tầng
  /// mở rộng), nên khỏi tốn thời gian gõ lại biến thể tầng sâu. `nil` → dùng `correction`.
  public var withoutDeepTier: (() -> TypoCorrector.Result)?

  public init(
    correction: @escaping () -> TypoCorrector.Result,
    withoutDeepTier: (() -> TypoCorrector.Result)? = nil
  ) {
    self.correction = correction
    self.withoutDeepTier = withoutDeepTier
  }
}

/// Dữ liệu ngoài cấu hình mà nhánh "Từ lạ" cần. Không truyền (`nil`) → `evaluate` không
/// bao giờ trả `.unknownVietnamese` (hành vi cũ).
public struct UnknownSyllableContext {
  /// Âm tiết thật theo khoá chuẩn (gồm allow/keep cá nhân khi bật).
  public var isRealSyllable: (String) -> Bool
  /// Chữ hoa đầu từ do tự viết hoa đầu câu (không phải người gõ Shift/CapsLock).
  public var firstLetterAutoCapitalized: Bool
  /// Gợi ý sửa (chỉ gọi khi thật sự trả `.unknownVietnamese`).
  public var suggestions: () -> [String]
  /// Gợi ý đầu của `suggestions` đủ chắc để tự thay (gọi sau `suggestions`).
  public var suggestionsAreConfident: () -> Bool = { false }

  public init(
    isRealSyllable: @escaping (String) -> Bool,
    firstLetterAutoCapitalized: Bool,
    suggestions: @escaping () -> [String],
    suggestionsAreConfident: @escaping () -> Bool = { false }
  ) {
    self.isRealSyllable = isRealSyllable
    self.firstLetterAutoCapitalized = firstLetterAutoCapitalized
    self.suggestions = suggestions
    self.suggestionsAreConfident = suggestionsAreConfident
  }
}

/// Ưu tiên khi một từ vừa là tiếng Việt hợp lệ vừa là tiếng Anh đã biết.
/// (`Defaults.Serializable` conformance nằm ở `App/Setting.swift`.)
public enum RestorePolicy: String, CaseIterable, Sendable {
  case vietnameseFirst
  case balanced
  case englishFirst
}

/// Dữ liệu từ điển `SpellDecisionEngine` cần. Bản thật (LexiconManager + SuggestionService +
/// EnVnReference) nằm ở `App/InputSettingsBridge.swift` (`AppSpellLexicon`).
public protocol SpellLexicon {
  func isVietnameseWord(_ word: String) -> Bool
  func isEnglishWord(_ word: String) -> Bool
  /// Danh sách "giữ tiếng Việt" (nhúng / gói cập nhật / cá nhân).
  func shouldKeepVietnamese(_ word: String) -> Bool
  /// Cặp khôi phục tiếng Anh cũ (`transformed` → `rawInput`) còn áp dụng.
  func shouldApplyLegacyRestore(transformed: String, rawInput: String) -> Bool
  /// Có mục tiếng Anh trong từ điển song ngữ (chỉ hỏi khi bật `useEnVnReference`).
  func hasEnglishReference(_ word: String) -> Bool
  /// Từ duy nhất trong từ điển có cùng dạng gập dấu với `word` (`nil` nếu không có hoặc
  /// có từ hai từ trở lên). Đúng bằng trường hợp duy nhất mà bảng xếp hạng Levenshtein cũ
  /// qua được `CommitPolicy.uniqueConfidentSuggestion` (điểm ≥ 0.88 chỉ đạt khi khoảng
  /// cách bằng 0; hai từ cùng khoảng cách 0 thì hoà điểm) — tra bảng băm thay cho quét
  /// cả từ điển ở mỗi lần xuống từ hỏng.
  func confidentSuggestion(for word: String) -> String?
  /// Danh sách tiếng Anh HẸP (khôi phục tức thì giữa từ, gồm từ "Cho phép" của người dùng):
  /// từ người gõ chủ ý muốn giữ tiếng Anh, không bao giờ được sửa sang tiếng Việt theo cụm.
  func isInstantRestoreEnglish(_ word: String) -> Bool
}

extension SpellLexicon {
  public func isInstantRestoreEnglish(_ word: String) -> Bool { false }
}

/// Pure configuration snapshot for `SpellDecisionEngine.evaluate(...)`.
public struct SpellDecisionConfig: Equatable, Sendable {
  public var spellCheckEnabled: Bool = true
  public var englishAutoRestoreEnabled: Bool = true
  public var restorePolicy: RestorePolicy = .balanced
  public var useEnVnReference: Bool = true
  /// Công tắc "Cho phép âm tiết ngoài từ điển" (khoá lưu `freeMarkModeEnabled`): bật thì không có từ lạ.
  public var allowsOutOfDictionarySyllables: Bool = false
  /// "Tự sửa lỗi gõ" (`autoTypoCorrection`): cổng của nhánh `.correctTypo`.
  public var autoTypoCorrection: Bool = true
  /// "Tự áp gợi ý độ tin cậy cao" (`autoApplyHighConfidenceSuggestion`): tắt thì không tự thay
  /// (nhánh `.correctTypo`), và nhánh `.suggest` khỏi tra từ khớp.
  public var autoApplyTypoCorrection: Bool = true
  /// Kiểu gõ của phím thô `rawInput`. Các luật đọc phím thô theo nghĩa Telex (dấu thanh
  /// gõ đúp, phần dư huỷ dấu, 3 nguyên âm gập thành 2) chỉ áp khi là `.Telex`.
  public var typingMethod: TypingMethods = .Telex

  public init(
    spellCheckEnabled: Bool = true,
    englishAutoRestoreEnabled: Bool = true,
    restorePolicy: RestorePolicy = .balanced,
    useEnVnReference: Bool = true,
    allowsOutOfDictionarySyllables: Bool = false,
    autoTypoCorrection: Bool = true,
    autoApplyTypoCorrection: Bool = true,
    typingMethod: TypingMethods = .Telex
  ) {
    self.spellCheckEnabled = spellCheckEnabled
    self.englishAutoRestoreEnabled = englishAutoRestoreEnabled
    self.restorePolicy = restorePolicy
    self.useEnVnReference = useEnVnReference
    self.allowsOutOfDictionarySyllables = allowsOutOfDictionarySyllables
    self.autoTypoCorrection = autoTypoCorrection
    self.autoApplyTypoCorrection = autoApplyTypoCorrection
    self.typingMethod = typingMethod
  }
  // Bản đọc từ cài đặt người dùng nằm ở `App/InputSettingsBridge.swift`.
}

// MARK: - Engine

/// Bản dùng chung của app (`shared`) dựng ở `App/InputSettingsBridge.swift`.
public final class SpellDecisionEngine {
  private let lexicon: SpellLexicon

  private let extremelyCommonVietnameseWords: Set<String> = [
    "mẹ", "ăn", "đi", "cho", "tôi", "anh", "em", "gì", "là", "và", "có", "không", "ở", "này",
    "của", "đã", "được", "trong", "người", "với", "một", "để", "những", "khi", "đến", "về",
    "tại", "cũng", "ra", "năm", "nhiều", "từ", "việc", "đồng", "nhà", "làm", "đó", "hiện",
    "ông", "vào", "học", "bị", "trên", "thể", "theo", "trường",
  ]

  private static let telexTripleVowels = ["ooo", "aaa", "eee", "uuu", "iii"]
  private static let repeatMarkKeys: Set<Character> = ["a", "e", "o", "w", "d"]
  private static let vnDoublePatterns = [
    "dd", "aa", "oo", "ee", "uu", "ww", "uw", "ow", "aw",
    "rr", "ss", "ff", "xx", "jj",
  ]

  /// Detect Telex mũ cancellation pattern (3 identical vowels collapsed to 2, e.g. `foooter` → `footer`).
  public static func isLikelyTelexCancellation(rawInput: String, transformed: String) -> Bool {
    let raw = rawInput.lowercased()
    let trans = transformed.lowercased()
    for triple in telexTripleVowels where raw.contains(triple) {
      let doubled = String(triple.prefix(2))
      if raw.replacingOccurrences(of: triple, with: doubled) == trans {
        return true
      }
    }
    return false
  }

  /// Màn hình là chữ Latin trơn và chỉ thiếu so với phím thô đúng các phím lặp huỷ dấu (`a/e/o/w/d`).
  public static func isTelexCancelResidue(rawInput: String, transformed: String) -> Bool {
    guard transformed.isASCIIAlphabeticWord else { return false }
    let raw = Array(rawInput.lowercased())
    let shown = Array(transformed.lowercased())
    guard raw.count > shown.count else { return false }
    var matched = 0
    for (i, key) in raw.enumerated() {
      if matched < shown.count, key == shown[matched] {
        matched += 1
        continue
      }
      let repeatsNeighbour = (i > 0 && raw[i - 1] == key)
        || (i + 1 < raw.count && raw[i + 1] == key)
      guard repeatMarkKeys.contains(key), repeatsNeighbour else { return false }
    }
    return matched == shown.count
  }

  /// Detect short ALL-CAPS English initialism (e.g. ARM, USA, API, OK).
  public static func isLikelyEnglishAcronym(_ raw: String) -> Bool {
    let chars = Array(raw)
    guard chars.count >= 2, chars.count <= 5 else { return false }
    guard chars.allSatisfy({ $0.isASCII && $0.isUppercase && $0.isLetter }) else {
      return false
    }
    let lower = raw.lowercased()
    if vnDoublePatterns.contains(where: { lower.contains($0) }) {
      return false
    }
    if let last = lower.last, TiengViet.TelexToneKeys[last] != nil {
      return false
    }
    return true
  }

  public init(lexicon: SpellLexicon) {
    self.lexicon = lexicon
  }

  private func isKnownEnglish(_ word: String, config: SpellDecisionConfig) -> Bool {
    if lexicon.isEnglishWord(word) { return true }
    return config.useEnVnReference && lexicon.hasEnglishReference(word)
  }

  public func evaluate(
    rawInput: String,
    transformed: String,
    needsRecovery: Bool,
    config cfg: SpellDecisionConfig,
    unknownSyllable: UnknownSyllableContext? = nil,
    typo: TypoContext? = nil
  ) -> SpellDecision {
    guard cfg.spellCheckEnabled else { return .keepVietnamese }
    guard !rawInput.isEmpty, !transformed.isEmpty else { return .keepVietnamese }

    let rawToken = rawInput.normalizedDictionaryToken
    let transformedToken = transformed.normalizedDictionaryToken
    guard !rawToken.isEmpty, !transformedToken.isEmpty else { return .keepRaw }

    // Short ALL-CAPS English acronym (ARM, USA, API); preserve valid ALL-CAPS VN words (TOÁN, HỌC).
    if cfg.englishAutoRestoreEnabled, Self.isLikelyEnglishAcronym(rawInput) {
      if isKnownEnglish(rawInput, config: cfg) || !lexicon.isVietnameseWord(transformed) {
        return .restoreRawEnglish(rawInput)
      }
    }

    // Ba luật dưới đọc phím thô theo nghĩa Telex; phím thô VNI (`trroi72` → "trời") không
    // mang nghĩa đó.
    let telexRawRules = cfg.typingMethod == .Telex

    // Consecutive doubled tone marks (ss/ff/rr/xx/jj) → keep raw (trừ khi bỏ phím lặp ra
    // một âm tiết thật chắc chắn: `vieetjj` → "việt").
    if telexRawRules, Telex.doubledToneSuffixes.contains(where: { rawToken.contains($0) }) {
      // Từ tiếng Anh có sẵn phím đúp (`traffic`, `address`, `current`): màn hình còn "trafic",
      // "ađress" — trả lại phím thô. Chữ trên màn hình tự là từ Anh/Việt (`off` → "of",
      // `ass` → "as") thì người gõ dùng phím đúp để huỷ dấu: giữ.
      if cfg.englishAutoRestoreEnabled, rawToken.isASCIIAlphabeticWord,
         isKnownEnglish(rawInput, config: cfg),
         !isKnownEnglish(transformed, config: cfg), !lexicon.isVietnameseWord(transformed) {
        return .restoreRawEnglish(rawInput)
      }
      if let fixed = typoDecision(rawInput: rawInput, transformed: transformed, config: cfg, context: typo) {
        return fixed
      }
      return .keepRaw
    }

    // Cancel residue from doubled repeat-mark keys (aa/oo/ee/ww/ddd), unless raw is a known EN word.
    // Gõ thừa phím huỷ dấu (`khooong` → "khoong") → sửa về âm tiết thật nếu chắc chắn.
    if telexRawRules, Self.isTelexCancelResidue(rawInput: rawInput, transformed: transformed),
       !isKnownEnglish(rawInput, config: cfg) {
      if let fixed = typoDecision(rawInput: rawInput, transformed: transformed, config: cfg, context: typo) {
        return fixed
      }
      return .keepRaw
    }

    if lexicon.shouldApplyLegacyRestore(transformed: transformed, rawInput: rawInput),
       cfg.englishAutoRestoreEnabled
    {
      return .restoreRawEnglish(rawInput)
    }

    if lexicon.shouldKeepVietnamese(transformed) {
      return .keepVietnamese
    }

    let isVietnameseWord = lexicon.isVietnameseWord(transformed)
    let rawIsEnglish = isKnownEnglish(rawInput, config: cfg)

    if cfg.englishAutoRestoreEnabled {
      if VietnameseText.hasDiacritic(transformedToken),
         !isVietnameseWord, !rawIsEnglish {
        if !needsRecovery {
          return diacriticNonVietnameseDecision(
            rawInput: rawInput, transformed: transformed,
            config: cfg, unknownSyllable: unknownSyllable, typo: typo)
        }
        // `needsRecovery == true`: không khôi phục tiếng Anh ở nhánh dưới mà rơi xuống
        // khối `if needsRecovery` để thử `typoDecision` rồi `.suggest` (như khi tắt
        // `englishAutoRestoreEnabled`).
      } else if !isVietnameseWord {
        if isKnownEnglish(transformed, config: cfg) {
          return .keepRaw
        }
        if !rawIsEnglish,
           let fixed = typoDecision(rawInput: rawInput, transformed: transformed, config: cfg, context: typo) {
          return fixed
        }
        if telexRawRules, Self.isLikelyTelexCancellation(rawInput: rawInput, transformed: transformed) {
          return .keepRaw
        }
        if rawToken.isASCIIAlphabeticWord, rawToken != transformedToken {
          return .restoreRawEnglish(rawInput)
        }
        if needsRecovery && rawIsEnglish {
          return .restoreRawEnglish(rawInput)
        }
      } else if rawIsEnglish {
        switch cfg.restorePolicy {
        case .englishFirst:
          return .restoreRawEnglish(rawInput)
        case .balanced:
          if VietnameseText.hasDiacritic(transformedToken) {
            return .keepVietnamese
          }
          return extremelyCommonVietnameseWords.contains(transformedToken)
            ? .keepVietnamese
            : .restoreRawEnglish(rawInput)
        case .vietnameseFirst:
          return .keepVietnamese
        }
      }
    }

    if needsRecovery {
      if isVietnameseWord {
        return .keepVietnamese
      }
      if !rawIsEnglish,
         let fixed = typoDecision(rawInput: rawInput, transformed: transformed, config: cfg, context: typo) {
        return fixed
      }
      // `.suggest` chỉ còn dùng để tự áp khi có đúng một từ khớp (không còn chỗ nào hiện
      // danh sách gợi ý): chỉ tra khi bật tự áp.
      guard cfg.autoApplyTypoCorrection,
            let word = lexicon.confidentSuggestion(for: transformed)
      else { return .suggest([]) }
      return .suggest([SuggestionCandidate(word: word, score: 1.0)])
    }

    if !cfg.englishAutoRestoreEnabled, !isVietnameseWord,
       VietnameseText.hasDiacritic(transformedToken) {
      return diacriticNonVietnameseDecision(
        rawInput: rawInput, transformed: transformed,
        config: cfg, unknownSyllable: unknownSyllable, typo: typo)
    }
    return .keepVietnamese
  }

  /// Quyết định cho chữ có dấu sạch (`needsRecovery == false`) không nằm trong từ điển Việt
  /// (nhánh bật & tắt khôi phục tiếng Anh): thử tự sửa an toàn trước khi áp chính sách "Từ lạ",
  /// cuối cùng giữ `.keepVietnamese`.
  private func diacriticNonVietnameseDecision(
    rawInput: String,
    transformed: String,
    config cfg: SpellDecisionConfig,
    unknownSyllable: UnknownSyllableContext?,
    typo: TypoContext?
  ) -> SpellDecision {
    // Chữ lạ sinh ra từ phím lặp (`cuaar` → "cuẩ" → "của"): sửa trước khi áp chính sách "Từ lạ".
    // Bật "Cho phép âm tiết ngoài từ điển" thì âm tiết sạch được giữ.
    if !cfg.allowsOutOfDictionarySyllables,
       let fixed = typoDecision(
         rawInput: rawInput, transformed: transformed, config: cfg, context: typo,
         requireSafeEdit: true) {
      return fixed
    }
    return unknownSyllableDecision(
      transformed: transformed, config: cfg, context: unknownSyllable) ?? .keepVietnamese
  }

  /// `.unknownVietnamese` nếu `transformed` (đã biết là có dấu, sạch, không có trong từ điển từ)
  /// là một âm tiết không phải âm tiết thật và không thuộc miễn trừ; `nil` thì bên gọi giữ quyết
  /// định cũ (`.keepVietnamese`).
  private func unknownSyllableDecision(
    transformed: String,
    config cfg: SpellDecisionConfig,
    context: UnknownSyllableContext?
  ) -> SpellDecision? {
    guard let context, !cfg.allowsOutOfDictionarySyllables else { return nil }
    guard UnknownSyllableRules.isCandidate(
      transformed, firstLetterAutoCapitalized: context.firstLetterAutoCapitalized)
    else { return nil }
    guard !context.isRealSyllable(transformed) else { return nil }
    let suggestions = Array(context.suggestions().prefix(3))
    return .unknownVietnamese(
      suggestions: suggestions,
      confident: !suggestions.isEmpty && context.suggestionsAreConfident())
  }

  /// `.correctTypo` khi bật tự sửa + tự áp, phím thô / chữ hiện tại không phải từ tiếng Anh
  /// đã biết, và `TypoCorrector` chắc chắn; `nil` thì bên gọi giữ quyết định cũ.
  private func typoDecision(
    rawInput: String,
    transformed: String,
    config cfg: SpellDecisionConfig,
    context: TypoContext?,
    requireSafeEdit: Bool = false,
    allowEnglishPhraseFix: Bool = false
  ) -> SpellDecision? {
    typoCandidate(
      rawInput: rawInput, transformed: transformed, config: cfg, context: context,
      requireSafeEdit: requireSafeEdit, allowEnglishPhraseFix: allowEnglishPhraseFix
    ).map { .correctTypo($0.word) }
  }

  /// Ứng viên `typoDecision` tự áp, lấy từ đúng bảng xếp hạng đã dùng để quyết định.
  private func typoCandidate(
    rawInput: String,
    transformed: String,
    config cfg: SpellDecisionConfig,
    context: TypoContext?,
    requireSafeEdit: Bool,
    allowEnglishPhraseFix: Bool
  ) -> TypoCorrector.Candidate? {
    guard let context, cfg.autoTypoCorrection, cfg.autoApplyTypoCorrection
    else { return nil }
    let english = isKnownEnglish(rawInput, config: cfg) || isKnownEnglish(transformed, config: cfg)
    if english {
      guard allowEnglishPhraseFix, !lexicon.isInstantRestoreEnglish(rawInput) else { return nil }
    }
    let result = english ? (context.withoutDeepTier ?? context.correction)() : context.correction()
    guard result.isConfident, !result.originalIsWord, let best = result.best,
          best.word != transformed.nfcLowercased,
          !requireSafeEdit || best.isAutoApplicable
    else { return nil }
    // Từ tiếng Anh chỉ được sửa khi nó là chữ Việt quên đúng một phím dấu và chữ sửa ghép trọn
    // cụm từ điển với các từ Việt vừa gõ (`cuộc` + `hop` → "họp").
    if english, best.edit != .insertMark || best.context < .bigram { return nil }
    return best
  }

  /// Chữ không dấu ở nhánh phím thô: âm tiết phải phổ biến tối thiểu chừng này (Zipf)…
  private static let unmarkedRawTypoMinZipf = 3.0
  /// …và phím thô ≥ 4 phím, trừ khi âm tiết rất phổ biến (Zipf ≥ mức này).
  private static let unmarkedShortRawMinZipf = 4.5

  /// Màn hình vẫn là phím thô (engine dừng xử lý, vd `thhanhf`, `sinhh`, `kais`, `gioi`): chỉ
  /// sửa an toàn (`Candidate.isAutoApplicable`: gõ lặp phím — tiếng Việt không có phụ âm /
  /// nguyên âm đôi trơn như `nn`, `hh`, `uu` —, phụ âm đầu sai luật, hoặc quên phím dấu /
  /// phím kề đã khớp cụm với ngữ cảnh), cùng
  /// các cổng của `typoDecision`. Kết quả không dấu thì thêm: âm tiết phổ biến, phím thô đủ
  /// dài, và không viết hoa chữ đầu do người gõ (nhiều khả năng là tên riêng: `Ann`, `Kimm`).
  public func unchangedRawTypoDecision(
    rawInput: String,
    config cfg: SpellDecisionConfig,
    typo: TypoContext?,
    firstLetterUserCapitalized: Bool = false
  ) -> SpellDecision? {
    // Viết tắt VIẾT HOA (`OCR`, `ARM`): `decide` giữ phím thô trước mọi luật khác, nhánh phím
    // thô này cũng vậy — trước GĐ10 nó chạy trước `decide` nên `OCR` sau chữ Việt thành "CỎ".
    if cfg.englishAutoRestoreEnabled, Self.isLikelyEnglishAcronym(rawInput) { return nil }
    guard cfg.spellCheckEnabled, !rawInput.isEmpty,
          let best = typoCandidate(
            rawInput: rawInput, transformed: rawInput, config: cfg, context: typo,
            requireSafeEdit: true, allowEnglishPhraseFix: !firstLetterUserCapitalized)
    else { return nil }
    let word = best.word
    // Sửa phỏng đoán (chèn phím dấu / phím kề) không áp cho chữ hoa đầu do người gõ — nhiều
    // khả năng là tên riêng.
    if best.edit.requiresContext || best.uncontested, firstLetterUserCapitalized { return nil }
    // Viết tắt khi chat (`mng`, `bnh`, `hqua`, `tgian`, `lquan`, `nma`): bỏ hay chèn một chữ
    // cũng ra chữ thật khớp cụm ("đi qua", "có mang"), nhưng người gõ không gõ sai.
    if KeySpaceCorrector.isAbbreviationMisread(
      raw: rawInput, word: word, edit: best.edit, method: cfg.typingMethod)
    { return nil }
    if VietnameseText.hasDiacritic(word) { return .correctTypo(word) }
    // Phím thô ngắn (3 phím) dễ là viết tắt / mã: chỉ sửa khi âm tiết rất phổ biến, hoặc
    // ứng viên đã ghép trọn cụm với ngữ cảnh trái (`ngày` + `kai` → "mai").
    guard !firstLetterUserCapitalized,
          best.zipf >= Self.unmarkedRawTypoMinZipf,
          rawInput.count >= 4 || best.zipf >= Self.unmarkedShortRawMinZipf || best.context >= .bigram
    else { return nil }
    return .correctTypo(word)
  }
}
