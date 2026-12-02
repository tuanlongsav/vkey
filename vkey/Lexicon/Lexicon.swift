//
//  Lexicon.swift
//  vkey
//
//  Lexicon core types (string normalization: `VKeyCore` `Input/VietnameseText.swift`).
//

import Foundation
import VKeyCore

// MARK: - Sources

/// Where a given lexicon's words came from. Influences ordering and conflict
/// resolution: `embedded` < `updatePackage` < `user`.
enum LexiconSource: String {
  case embedded
  case updatePackage
  case user
}

// MARK: - In-memory lexicon

struct InMemoryLexicon {
  let version: Int
  let source: LexiconSource
  let words: Set<String>

  func contains(_ word: String) -> Bool {
    words.contains(word.normalizedDictionaryToken)
  }
}
