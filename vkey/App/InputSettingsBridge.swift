//
//  InputSettingsBridge.swift
//  vkey
//
//  Cầu nối Defaults / LexiconManager → các kiểu thuần của gói `VKeyCore`
//  (`TypingEnvironment`, `SpellDecisionConfig`, `SpellLexicon`, nguồn macro).
//

import Defaults
import Foundation
import VKeyCore

extension TypingEnvironment {
  private static let unknownSyllablePolicyCache = DefaultsDerivedCache<UnknownSyllablePolicy>(
    .unknownSyllablePolicy
  ) { Defaults[.unknownSyllablePolicy] }

  /// Đọc tuỳ chọn hiện tại + từ điển dùng chung (mọi cờ `Defaults` đọc qua `DefaultsDerivedCache`).
  /// Dựng mỗi lời gọi `push`/`pop`.
  static var current: TypingEnvironment {
    let lexicon = LexiconManager.shared
    let options = EngineOptions.currentFromDefaults
    return TypingEnvironment(
      options: options,
      isInstantRestoreEnglish: { lexicon.isInstantRestoreEnglish($0) },
      isVietnameseWord: { lexicon.isVietnameseWord($0) },
      isRealSyllable: { lexicon.isRealSyllable($0) },
      canReachSyllable: { lexicon.canReachSyllable($0) },
      unknownSyllablePolicy: unknownSyllablePolicyCache.value,
      allowsOutOfDictionarySyllables: options.freeMarkModeEnabled
    )
  }
}

extension SpellDecisionConfig {
  private static let configCache = DefaultsDerivedCache<SpellDecisionConfig>(
    .spellCheckEnabled, .englishAutoRestoreEnabled, .restorePolicy, .useEnVnReference,
    .freeMarkModeEnabled, .autoTypoCorrection, .autoApplyHighConfidenceSuggestion, .typingMethod
  ) {
    SpellDecisionConfig(
      spellCheckEnabled: Defaults[.spellCheckEnabled],
      englishAutoRestoreEnabled: Defaults[.englishAutoRestoreEnabled],
      restorePolicy: Defaults[.restorePolicy],
      useEnVnReference: Defaults[.useEnVnReference],
      allowsOutOfDictionarySyllables: Defaults[.freeMarkModeEnabled],
      autoTypoCorrection: Defaults[.autoTypoCorrection],
      autoApplyTypoCorrection: Defaults[.autoApplyHighConfidenceSuggestion],
      // Đường gõ (`CommitPolicy.evaluate`) ghi đè bằng kiểu gõ của bộ xử lý.
      typingMethod: Defaults[.typingMethod]
    )
  }

  static var currentFromDefaults: SpellDecisionConfig { configCache.value }
}

extension TypoCorrector.Lookup {
  private struct LookupFlags: Sendable {
    let adjacentKeyCorrection: Bool
    let realWordHabitCorrection: Bool
  }

  private static let flagsCache = DefaultsDerivedCache<LookupFlags>(
    .adjacentKeyCorrection, .realWordHabitCorrection
  ) {
    LookupFlags(
      adjacentKeyCorrection: Defaults[.adjacentKeyCorrection],
      realWordHabitCorrection: Defaults[.realWordHabitCorrection]
    )
  }

  /// Từ điển tự sửa nhúng + tần suất từ / cụm có nghĩa người dùng hay gõ + cặp tin cậy của sổ
  /// lỗi gõ (thống kê cục bộ).
  static var current: TypoCorrector.Lookup {
    let dictionary = AutocorrectDictionary.shared
    let flags = flagsCache.value
    return TypoCorrector.Lookup(
      frequency: { dictionary.frequency($0) },
      containsPhrase: { dictionary.containsPhrase($0) },
      personal: UsageStatistics.shared.personalUsage(),
      phraseFrequency: { dictionary.phraseFrequency($0) },
      isPhrasePrefix: { dictionary.isPhrasePrefix($0) },
      adjacentKeyCorrection: flags.adjacentKeyCorrection,
      realWordHabitCorrection: flags.realWordHabitCorrection,
      bigrams: { dictionary.bigramTable },
      trustedTypos: UsageStatistics.shared.trustedTypoPairs()
    )
  }
}

/// `SpellLexicon` thật: từ điển đang dùng + gợi ý chính tả + từ điển song ngữ.
struct AppSpellLexicon: SpellLexicon {
  let lexiconManager: LexiconManager
  let suggestionService: SuggestionService
  let enVnReference: EnVnReference

  init(
    lexiconManager: LexiconManager = .shared,
    suggestionService: SuggestionService = .shared,
    enVnReference: EnVnReference = .shared
  ) {
    self.lexiconManager = lexiconManager
    self.suggestionService = suggestionService
    self.enVnReference = enVnReference
  }

  func isVietnameseWord(_ word: String) -> Bool { lexiconManager.isVietnameseWord(word) }
  func isEnglishWord(_ word: String) -> Bool { lexiconManager.isEnglishWord(word) }
  func shouldKeepVietnamese(_ word: String) -> Bool { lexiconManager.shouldKeepVietnamese(word) }

  func shouldApplyLegacyRestore(transformed: String, rawInput: String) -> Bool {
    lexiconManager.shouldApplyLegacyRestore(transformed: transformed, rawInput: rawInput)
  }

  func hasEnglishReference(_ word: String) -> Bool {
    enVnReference.lookupEnglish(word) != nil
  }

  func confidentSuggestion(for word: String) -> String? {
    suggestionService.uniqueFoldedMatch(for: word)
  }

  func isInstantRestoreEnglish(_ word: String) -> Bool {
    lexiconManager.isInstantRestoreEnglish(word)
  }
}

extension SpellDecisionEngine {
  static let shared = SpellDecisionEngine(lexicon: AppSpellLexicon())

  /// `evaluate` với cấu hình đọc từ Defaults tại thời điểm gọi; kiểu gõ của phím thô
  /// truyền tường minh (như `CommitPolicy.evaluate`), không theo kiểu gõ đã lưu.
  func evaluate(
    rawInput: String, transformed: String, needsRecovery: Bool, method: TypingMethods = .Telex
  ) -> SpellDecision {
    var config = SpellDecisionConfig.currentFromDefaults
    config.typingMethod = method
    return evaluate(
      rawInput: rawInput,
      transformed: transformed,
      needsRecovery: needsRecovery,
      config: config
    )
  }
}

extension MacroExpander {
  /// Bảng macro đã giải mã (tránh giải mã JSON lại ở mọi phím kết từ).
  private static let macrosCache = DefaultsDerivedCache<[Macro]>(.macros) {
    Defaults[.macros]
  }

  /// Chỉ mục O(1) cho đường nóng phím kết từ (làm mới đồng bộ qua KVO khi `.macros` đổi).
  private static let macroIndexCache = DefaultsDerivedCache<MacroExpander.MacroIndex>(.macros) {
    MacroExpander.MacroIndex(macros: Defaults[.macros])
  }

  static var cachedMacros: [Macro] {
    macrosCache.value
  }

  static var cachedMacroIndex: MacroExpander.MacroIndex {
    macroIndexCache.value
  }
}
