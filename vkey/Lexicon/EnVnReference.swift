//
//  EnVnReference.swift
//  vkey
//
//  Bilingual reference lookup: English ↔ Vietnamese. Introduced in 1.5.0 as
//  the foundation for two user-visible features:
//
//  1. Translation HUD (Phase 5.3) — when the user types an English word in
//     Vietnamese mode and we restore it, we can simultaneously surface the
//     Vietnamese candidate(s) so they're discoverable.
//  2. Better SpellDecisionEngine choices (Phase 4.4) — knowing that "love"
//     has a Vietnamese rendering lets us prefer English restoration over a
//     fuzzy Vietnamese suggestion when ambiguous.
//
//  Data source attribution (kept in lexicon-update.json's `_meta` block):
//  - English Wiktionary via Wiktextract / Kaikki.org, CC BY-SA 4.0.
//  - English frequency baseline: wordfreq by Robyn Speer (MIT + CC BY-SA 4.0
//    for Wiktionary-derived data).
//
//  No data is bundled inside this file — the embedded English/Vietnamese
//  word lists in `EmbeddedLexiconData` already serve as a fallback so the
//  app works offline before the first lexicon update lands.
//

import Foundation
import os
import VKeyCore

/// Read-mostly bidirectional dictionary. Loads are infrequent (on app
/// startup + when the user pulls a fresh `lexicon-update.json`); reads are
/// hot (every committed word the user types).
final class EnVnReference {

  private final class ReferenceSnapshot: @unchecked Sendable {
    let enToVn: [String: [String]]
    let vnToEn: [String: [String]]

    static let empty = ReferenceSnapshot(enToVn: [:], vnToEn: [:])

    init(enToVn: [String: [String]], vnToEn: [String: [String]]) {
      self.enToVn = enToVn
      self.vnToEn = vnToEn
    }
  }

  private let snapshotLock = OSAllocatedUnfairLock<ReferenceSnapshot>(initialState: .empty)

  private var currentSnapshot: ReferenceSnapshot {
    snapshotLock.withLock { $0 }
  }

  /// English → Vietnamese candidate translations.
  var enToVn: [String: [String]] {
    currentSnapshot.enToVn
  }

  /// Vietnamese → English candidate translations. Reverse map for the
  /// Dictionary Browser; the spell engine doesn't read this hot path.
  var vnToEn: [String: [String]] {
    currentSnapshot.vnToEn
  }

  /// Singleton instance shared with `LexiconManager`.
  static let shared = EnVnReference()

  /// Load a freshly-decoded package's bilingual maps into memory. Old
  /// content is fully replaced (idempotent). Safe to call from any thread —
  /// swaps an immutable snapshot under a short unfair lock.
  func load(en2vn: [String: [String]]?, vn2en: [String: [String]]?) {
    var enToVn: [String: [String]] = [:]
    if let en2vn {
      enToVn.reserveCapacity(en2vn.count)
      for (rawKey, value) in en2vn {
        let key = rawKey.normalizedDictionaryToken
        guard !key.isEmpty else { continue }
        enToVn[key] = value
      }
    }
    var vnToEn: [String: [String]] = [:]
    if let vn2en {
      vnToEn.reserveCapacity(vn2en.count)
      for (rawKey, value) in vn2en {
        let key = rawKey.normalizedDictionaryToken
        guard !key.isEmpty else { continue }
        vnToEn[key] = value
      }
    }
    let nextSnapshot = ReferenceSnapshot(enToVn: enToVn, vnToEn: vnToEn)
    snapshotLock.withLock { $0 = nextSnapshot }
  }

  /// English word → Vietnamese candidates, or nil if not present.
  /// Lookup is case-insensitive (token-normalised).
  func lookupEnglish(_ word: String) -> [String]? {
    let key = word.normalizedDictionaryToken
    guard !key.isEmpty else { return nil }
    return currentSnapshot.enToVn[key]
  }

  /// Fast path khi caller đã chuẩn hoá `normalizedDictionaryToken`.
  func lookupEnglishNormalized(_ normalizedToken: String) -> [String]? {
    guard !normalizedToken.isEmpty else { return nil }
    return currentSnapshot.enToVn[normalizedToken]
  }

  /// Vietnamese word → English candidates, or nil if not present.
  func lookupVietnamese(_ word: String) -> [String]? {
    let key = word.normalizedDictionaryToken
    guard !key.isEmpty else { return nil }
    return currentSnapshot.vnToEn[key]
  }

  /// Counts useful for the Diagnostics panel.
  var entryCount: (en: Int, vn: Int) {
    let snap = currentSnapshot
    return (snap.enToVn.count, snap.vnToEn.count)
  }

}
