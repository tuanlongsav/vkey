//
//  PersonalDictMiner.swift
//  vkey
//
//  Pure mining logic that turns weekly word streaks into personal-dictionary
//  review suggestions, with length-bucketed Levenshtein anti-mash filtering.
//

import Foundation
import VKeyCore

enum PersonalDictMiner {

  struct PromotionResult: Equatable {
    let allow: [String]
    let keep: [String]
  }

  /// Pure promotion rule core (tested directly without global Defaults).
  static func computePromotion(
    enRestoreStreak: [String: Int],
    vnKeepStreak: [String: Int],
    existingAllow: Set<String>,
    existingKeep: Set<String>,
    existingDeny: Set<String>,
    threshold: Int = 5,
    maxBatch: Int = 10
  ) -> PromotionResult {
    var newAllow: [String] = []
    for (token, count) in enRestoreStreak where count >= threshold {
      let n = token.normalizedDictionaryToken
      guard n.count >= 2, n.isASCIIAlphabeticWord else { continue }
      if existingAllow.contains(n) || existingDeny.contains(n) { continue }
      newAllow.append(n)
    }

    var newKeep: [String] = []
    for (token, count) in vnKeepStreak where count >= threshold {
      let n = token.normalizedDictionaryToken
      guard n.count >= 2 else { continue }
      if existingKeep.contains(n) || existingDeny.contains(n) { continue }
      let hasNonAscii = n.unicodeScalars.contains { $0.value > 127 }
      guard hasNonAscii else { continue }
      newKeep.append(n)
    }

    return PromotionResult(
      allow: Array(newAllow.prefix(maxBatch)),
      keep: Array(newKeep.prefix(maxBatch))
    )
  }

  /// Compute pending suggestions for user review in `PersonalDictSuggestionSheet`.
  static func computePendingSuggestions(
    enRestoreStreak: [String: Int],
    vnKeepStreak: [String: Int],
    personal: LexiconManager.PersonalDictionary,
    lexicon: LexiconManager = .shared,
    threshold: Int = 5,
    now: Date = Date()
  ) -> [PendingDictSuggestion] {
    var out: [PendingDictSuggestion] = []
    var indexedEnWords: [Int: [IndexedASCIIWord]]?

    for (token, count) in enRestoreStreak where count >= threshold {
      let n = token.normalizedDictionaryToken
      guard n.count >= 2, n.isASCIIAlphabeticWord else { continue }
      if personal.allow.contains(n) || personal.deny.contains(n) { continue }
      if lexicon.isVietnameseWord(n) { continue }
      if lexicon.isKnownEnglish(n) { continue }
      if indexedEnWords == nil {
        indexedEnWords = buildIndexedEnglishBuckets(lexicon: lexicon)
      }
      if looksLikeKeyboardMashing(n, indexedByLen: indexedEnWords!) { continue }
      out.append(PendingDictSuggestion(word: n, count: count, kind: .allow, suggestedAt: now))
    }

    for (token, count) in vnKeepStreak where count >= threshold {
      let n = token.normalizedDictionaryToken
      guard n.count >= 2 else { continue }
      if personal.keep.contains(n) || personal.deny.contains(n) { continue }
      let hasNonAscii = n.unicodeScalars.contains { $0.value > 127 }
      guard hasNonAscii else { continue }
      if lexicon.isVietnameseWord(n) { continue }
      out.append(PendingDictSuggestion(word: n, count: count, kind: .keep, suggestedAt: now))
    }

    return out
  }

  /// Biểu diễn gọn 26 tần suất chữ cái ASCII (`a`…`z`) trên 4 thanh ghi `UInt64` (0 cấp phát heap).
  /// Cận dưới chặt cho khoảng cách Levenshtein: `max(sum(max(0, a_i - b_i)), sum(max(0, b_i - a_i)))`
  /// — mỗi phép chèn/xoá/thay thế giảm tối đa 1 ở mỗi vế nên không bao giờ lọc nhầm.
  private struct ASCIIHistogram {
    var g0: UInt64 = 0  // a..g (0..6)
    var g1: UInt64 = 0  // h..n (7..13)
    var g2: UInt64 = 0  // o..u (14..20)
    var g3: UInt64 = 0  // v..z (21..25)

    init?(asciiBytes: [UInt8]) {
      for b in asciiBytes {
        guard b >= 0x61 && b <= 0x7A else { return nil }
        let idx = Int(b &- 0x61)
        if idx < 7 {
          g0 &+= 1 << (idx &* 8)
        } else if idx < 14 {
          g1 &+= 1 << ((idx &- 7) &* 8)
        } else if idx < 21 {
          g2 &+= 1 << ((idx &- 14) &* 8)
        } else {
          g3 &+= 1 << ((idx &- 21) &* 8)
        }
      }
    }

    @inline(__always)
    static func lowerBound(_ a: ASCIIHistogram, _ b: ASCIIHistogram) -> Int {
      var pos = 0
      var neg = 0
      @inline(__always)
      func accum(_ x: UInt64, _ y: UInt64, count: Int) {
        var shift = 0
        for _ in 0..<count {
          let ca = Int((x >> shift) & 0xFF)
          let cb = Int((y >> shift) & 0xFF)
          if ca > cb { pos &+= (ca &- cb) }
          else if cb > ca { neg &+= (cb &- ca) }
          shift &+= 8
        }
      }
      accum(a.g0, b.g0, count: 7)
      accum(a.g1, b.g1, count: 7)
      accum(a.g2, b.g2, count: 7)
      accum(a.g3, b.g3, count: 5)
      return max(pos, neg)
    }
  }

  private struct IndexedASCIIWord {
    let raw: String
    let bytes: [UInt8]
    let histogram: ASCIIHistogram?

    init(_ word: String) {
      self.raw = word
      var buf: [UInt8] = []
      buf.reserveCapacity(word.utf8.count)
      var allASCII = true
      for b in word.utf8 {
        if b >= 0x61 && b <= 0x7A {
          buf.append(b)
        } else {
          allASCII = false
          break
        }
      }
      if allASCII {
        self.bytes = buf
        self.histogram = ASCIIHistogram(asciiBytes: buf)
      } else {
        self.bytes = []
        self.histogram = nil
      }
    }
  }

  private static func hasEnglishVowel(_ word: String) -> Bool {
    for b in word.utf8 {
      switch b {
      case 0x61, 0x65, 0x69, 0x6F, 0x75, 0x79,  // a e i o u y
           0x41, 0x45, 0x49, 0x4F, 0x55, 0x59:  // A E I O U Y
        return true
      default:
        continue
      }
    }
    return false
  }

  /// Levenshtein dải hẹp (`|i - j| <= maxDist`) có cắt sớm theo hàng trên hai mảng byte ASCII.
  /// Toán học tương đương 100% với `StringDistance.levenshtein(a, b) <= maxDist`.
  private static func bandedLevenshteinWithin(
    _ a: [UInt8], _ b: [UInt8], maxDist: Int
  ) -> Bool {
    let m = a.count
    let n = b.count
    if abs(m - n) > maxDist { return false }
    if m == 0 { return n <= maxDist }
    if n == 0 { return m <= maxDist }

    let inf = maxDist + 1
    var prev = [Int](repeating: inf, count: n + 1)
    var curr = [Int](repeating: inf, count: n + 1)
    for j in 0...min(n, maxDist) { prev[j] = j }

    for i in 1...m {
      let jMin = max(1, i - maxDist)
      let jMax = min(n, i + maxDist)
      curr[0] = i <= maxDist ? i : inf
      if jMin > 1 { curr[jMin - 1] = inf }
      var rowMin = curr[0]
      let ai = a[i - 1]
      for j in jMin...jMax {
        let cost = ai == b[j - 1] ? 0 : 1
        let del = prev[j] + 1
        let ins = curr[j - 1] + 1
        let sub = prev[j - 1] + cost
        let v = min(min(del, ins), sub)
        curr[j] = v
        if v < rowMin { rowMin = v }
      }
      if jMax < n { curr[jMax + 1] = inf }
      if rowMin > maxDist { return false }
      swap(&prev, &curr)
    }
    return prev[n] <= maxDist
  }

  static func looksLikeKeyboardMashing(_ word: String, enWordsByLen: [Int: [String]]) -> Bool {
    if word.count > 18 { return true }
    guard hasEnglishVowel(word) else { return true }

    let maxDist = max(2, word.count / 4)
    let lo = max(1, word.count - maxDist)
    let hi = word.count + maxDist
    let query = IndexedASCIIWord(word)

    for len in lo...hi {
      guard let candidates = enWordsByLen[len] else { continue }
      for c in candidates {
        if let qHist = query.histogram {
          let cand = IndexedASCIIWord(c)
          if let cHist = cand.histogram {
            if ASCIIHistogram.lowerBound(qHist, cHist) > maxDist { continue }
            if bandedLevenshteinWithin(query.bytes, cand.bytes, maxDist: maxDist) { return false }
            continue
          }
        }
        if StringDistance.levenshtein(word, c) <= maxDist { return false }
      }
    }
    return true
  }

  private static func looksLikeKeyboardMashing(
    _ word: String,
    indexedByLen: [Int: [IndexedASCIIWord]]
  ) -> Bool {
    if word.count > 18 { return true }
    guard hasEnglishVowel(word) else { return true }

    let maxDist = max(2, word.count / 4)
    let lo = max(1, word.count - maxDist)
    let hi = word.count + maxDist
    let query = IndexedASCIIWord(word)

    for len in lo...hi {
      guard let candidates = indexedByLen[len] else { continue }
      for cand in candidates {
        if let qHist = query.histogram, let cHist = cand.histogram {
          if ASCIIHistogram.lowerBound(qHist, cHist) > maxDist { continue }
          if bandedLevenshteinWithin(query.bytes, cand.bytes, maxDist: maxDist) { return false }
        } else if StringDistance.levenshtein(word, cand.raw) <= maxDist {
          return false
        }
      }
    }
    return true
  }

  private static func buildIndexedEnglishBuckets(
    lexicon: LexiconManager
  ) -> [Int: [IndexedASCIIWord]] {
    let all = lexicon.englishWordsSnapshot()
    var buckets: [Int: [IndexedASCIIWord]] = [:]
    for w in all {
      buckets[w.count, default: []].append(IndexedASCIIWord(w))
    }
    return buckets
  }
}
