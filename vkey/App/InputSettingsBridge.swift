//
//  InputSettingsBridge.swift
//  vkey
//
//  Cầu nối Defaults / LexiconManager → các kiểu thuần của `Input/`
//  (`TypingEnvironment`, `SpellDecisionConfig`, nguồn macro).
//

import Defaults
import Foundation

extension TypingEnvironment {
  /// Đọc tuỳ chọn hiện tại + từ điển dùng chung. Dựng mỗi lời gọi `push`/`pop`.
  static var current: TypingEnvironment {
    let lexicon = LexiconManager.shared
    let options = EngineOptions.currentFromDefaults
    return TypingEnvironment(
      options: options,
      isInstantRestoreEnglish: { lexicon.isInstantRestoreEnglish($0) },
      isVietnameseWord: { lexicon.isVietnameseWord($0) },
      isRealSyllable: { lexicon.isRealSyllable($0) },
      canReachSyllable: { lexicon.canReachSyllable($0) },
      unknownSyllablePolicy: Defaults[.unknownSyllablePolicy],
      allowsOutOfDictionarySyllables: options.freeMarkModeEnabled
    )
  }
}

extension SpellDecisionConfig {
  static var currentFromDefaults: SpellDecisionConfig {
    SpellDecisionConfig(
      spellCheckEnabled: Defaults[.spellCheckEnabled],
      englishAutoRestoreEnabled: Defaults[.englishAutoRestoreEnabled],
      restorePolicy: Defaults[.restorePolicy],
      useEnVnReference: Defaults[.useEnVnReference],
      suggestionEnabled: Defaults[.suggestionEnabled],
      allowsOutOfDictionarySyllables: Defaults[.freeMarkModeEnabled]
    )
  }
}

extension SpellDecisionEngine {
  /// `evaluate` với cấu hình đọc từ Defaults tại thời điểm gọi.
  func evaluate(rawInput: String, transformed: String, needsRecovery: Bool) -> SpellDecision {
    evaluate(
      rawInput: rawInput,
      transformed: transformed,
      needsRecovery: needsRecovery,
      config: .currentFromDefaults
    )
  }
}

extension MacroExpander {
  /// Bảng macro đã giải mã (tránh giải mã JSON lại ở mọi phím kết từ).
  private static let macrosCache = DefaultsDerivedCache<[Macro]>(.macros) {
    Defaults[.macros]
  }

  static var cachedMacros: [Macro] {
    macrosCache.value
  }
}
