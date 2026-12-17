//
//  PhraseTracker.swift
//  vkey
//
//  Sliding-window tracker for consecutive Vietnamese (2–4 gram) and
//  English/raw (2–3 gram) phrases, plus aggregation and deletion helpers.
//

import Defaults
import Foundation
import VKeyCore

struct PhraseTracker {
  enum Kind { case vietnamese, english }

  private var recentVnQueue: [String] = []
  private var recentEnQueue: [String] = []

  var isEnglishEmpty: Bool { recentEnQueue.isEmpty }

  mutating func resetAll() {
    recentVnQueue.removeAll()
    recentEnQueue.removeAll()
  }

  mutating func resetVietnamese() {
    recentVnQueue.removeAll()
  }

  mutating func resetEnglish() {
    recentEnQueue.removeAll()
  }

  /// Hư từ tiếng Anh đóng (mạo từ, giới từ, liên từ, trợ động từ, đại từ cơ bản) dùng để
  /// ẩn cụm thuần hư từ (`in the`, `of the`, `to be`, `is a`, `and the`…) khỏi danh sách
  /// "Cụm từ tiếng Anh dùng nhiều", vẫn giữ mọi cụm có ít nhất một thực từ (`out of memory`,
  /// `end of line`, `about email`, `pull request`).
  static let englishFunctionWords: Set<String> = [
    "a", "an", "and", "are", "as", "at", "be", "been", "being", "but", "by",
    "can", "could", "did", "do", "does", "for", "from", "had", "has", "have",
    "he", "her", "him", "his", "i", "if", "in", "into", "is", "it", "its",
    "may", "me", "might", "must", "my", "no", "nor", "not", "of", "off", "on",
    "or", "our", "out", "shall", "she", "should", "so", "than", "that", "the",
    "their", "them", "then", "there", "these", "they", "this", "those", "to",
    "up", "us", "was", "we", "were", "what", "when", "where", "which", "who",
    "will", "with", "would", "you", "your",
  ]

  /// `true` nếu mọi từ trong cụm tiếng Anh đều là hư từ (`in the`, `of the`, `to be`…).
  static func isPureEnglishFunctionPhrase(_ phrase: String) -> Bool {
    let parts = phrase.split(separator: " ")
    return !parts.isEmpty && parts.allSatisfy { englishFunctionWords.contains(String($0).normalizedDictionaryToken) }
  }

  mutating func recordVietnamese(
    token: String,
    into bucket: inout WeekBucket,
    prevalidated: Bool = false
  ) {
    recentVnQueue.append(token)
    if recentVnQueue.count > 4 {
      recentVnQueue.removeFirst(recentVnQueue.count - 4)
    }
    if prevalidated {
      // Mọi token trong hàng đợi đều đã qua `UsageStatistics.isStatVietnameseWord`; chỉ cần
      // kiểm tra độ dài ≥ 2 ký tự cho từng âm tiết từ cuối trở lên (tránh hỏi lại từ điển 9 lần/từ).
      guard token.count >= 2 else { return }
      let count = recentVnQueue.count
      if count >= 2, recentVnQueue[count - 2].count >= 2 {
        let p2 = "\(recentVnQueue[count - 2]) \(token)"
        bucket.vnPhraseCounts2[p2, default: 0] += 1
        if count >= 3, recentVnQueue[count - 3].count >= 2 {
          let p3 = "\(recentVnQueue[count - 3]) \(p2)"
          bucket.vnPhraseCounts3[p3, default: 0] += 1
          if count >= 4, recentVnQueue[count - 4].count >= 2 {
            let p4 = "\(recentVnQueue[count - 4]) \(p3)"
            bucket.vnPhraseCounts4[p4, default: 0] += 1
          }
        }
      }
      return
    }
    if recentVnQueue.count >= 2 {
      let words2 = Array(recentVnQueue.suffix(2))
      if Self.isMeaningfulVietnamesePhrase(words2) {
        bucket.vnPhraseCounts2[words2.joined(separator: " "), default: 0] += 1
      }
    }
    if recentVnQueue.count >= 3 {
      let words3 = Array(recentVnQueue.suffix(3))
      if Self.isMeaningfulVietnamesePhrase(words3) {
        bucket.vnPhraseCounts3[words3.joined(separator: " "), default: 0] += 1
      }
    }
    if recentVnQueue.count >= 4 {
      let words4 = Array(recentVnQueue.suffix(4))
      if Self.isMeaningfulVietnamesePhrase(words4) {
        bucket.vnPhraseCounts4[words4.joined(separator: " "), default: 0] += 1
      }
    }
  }

  mutating func recordEnglish(token: String, into bucket: inout WeekBucket) {
    recentEnQueue.append(token)
    if recentEnQueue.count > 3 {
      recentEnQueue.removeFirst(recentEnQueue.count - 3)
    }
    if recentEnQueue.count >= 2 {
      let phrase2 = recentEnQueue.suffix(2).joined(separator: " ")
      bucket.enPhraseCounts2[phrase2, default: 0] += 1
    }
    if recentEnQueue.count >= 3 {
      let phrase3 = recentEnQueue.suffix(3).joined(separator: " ")
      bucket.enPhraseCounts3[phrase3, default: 0] += 1
    }
  }

  /// Cụm tiếng Việt có nghĩa: mọi token ≥ 2 ký tự và là âm tiết Việt có nghĩa trong từ điển
  /// (hoặc `personal.keep`, hoặc từ có dấu trong `personal.allow`; không nhận từ tiếng Anh ASCII
  /// nằm trong `personal.allow`).
  static func isMeaningfulVietnamesePhrase(_ words: [String]) -> Bool {
    guard words.count >= 2 else { return false }
    let lexicon = LexiconManager.shared
    let usePersonal = LexiconManager.isPersonalDictionaryEnabled
    let personal = usePersonal ? lexicon.personalDictionary() : nil
    for word in words {
      let lower = word.nfcDictionaryToken
      guard lower.count >= 2 else { return false }
      if let personal {
        if personal.isDenied(lower) { return false }
        if personal.keep.contains(lower) { continue }
        if personal.allowsVietnameseWithDiacritic(lower) { continue }
      }
      if !lexicon.isMeaningfulVietnameseSyllable(lower) { return false }
    }
    return true
  }

  static func aggregatedVietnamesePhrases(
    from bucket: WeekBucket,
    minWords: Int,
    maxWords: Int,
    threshold: Int,
    excludePureFunction: Bool = true
  ) -> [WordCount] {
    var out: [String: Int] = [:]
    func collect(_ source: [String: Int]) {
      for (phrase, count) in source where count >= threshold {
        if excludePureFunction, MeaningfulUsageModel.isPureFunctionPhrase(phrase) { continue }
        out[phrase] = count
      }
    }
    if minWords <= 2 && maxWords >= 2 { collect(bucket.vnPhraseCounts2) }
    if minWords <= 3 && maxWords >= 3 { collect(bucket.vnPhraseCounts3) }
    if minWords <= 4 && maxWords >= 4 { collect(bucket.vnPhraseCounts4) }
    return out
      .map { WordCount(word: $0.key, count: $0.value) }
      .sorted { $0.count != $1.count ? $0.count > $1.count : $0.word < $1.word }
  }

  static func aggregatedEnglishPhrases(
    from bucket: WeekBucket,
    minWords: Int,
    maxWords: Int,
    threshold: Int,
    excludePureFunction: Bool = true
  ) -> [WordCount] {
    var out: [String: Int] = [:]
    func collect(_ source: [String: Int]) {
      for (phrase, count) in source where count >= threshold {
        if excludePureFunction, Self.isPureEnglishFunctionPhrase(phrase) { continue }
        out[phrase] = count
      }
    }
    if minWords <= 2 && maxWords >= 2 { collect(bucket.enPhraseCounts2) }
    if minWords <= 3 && maxWords >= 3 { collect(bucket.enPhraseCounts3) }
    return out
      .map { WordCount(word: $0.key, count: $0.value) }
      .sorted { $0.count != $1.count ? $0.count > $1.count : $0.word < $1.word }
  }

  static func removePhrase(_ phrase: String, kind: Kind, from bucket: inout WeekBucket) {
    let rawKey = phrase
      .split(separator: " ", omittingEmptySubsequences: true)
      .joined(separator: " ")
    let normalizedKey = phrase
      .split(separator: " ", omittingEmptySubsequences: true)
      .map { String($0).nfcDictionaryToken }
      .filter { !$0.isEmpty }
      .joined(separator: " ")
    guard !normalizedKey.isEmpty || !rawKey.isEmpty else { return }
    let keys = rawKey == normalizedKey ? [normalizedKey] : [rawKey, normalizedKey]
    for key in keys where !key.isEmpty {
      switch kind {
      case .vietnamese:
        bucket.vnPhraseCounts2.removeValue(forKey: key)
        bucket.vnPhraseCounts3.removeValue(forKey: key)
        bucket.vnPhraseCounts4.removeValue(forKey: key)
      case .english:
        bucket.enPhraseCounts2.removeValue(forKey: key)
        bucket.enPhraseCounts3.removeValue(forKey: key)
      }
    }
  }
}
