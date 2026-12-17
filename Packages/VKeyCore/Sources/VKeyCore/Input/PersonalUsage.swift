//
//  PersonalUsage.swift
//  VKeyCore
//
//  Tần suất các từ / cụm tiếng Việt có nghĩa người dùng hay gõ (tách từ `TypoCorrector.swift`).
//

import Foundation

/// Tần suất các từ / cụm tiếng Việt CÓ NGHĨA người dùng hay gõ (chỉ đọc, từ thống kê
/// cục bộ). Tần suất từ đơn chỉ đổi thứ tự ứng viên; cụm có nghĩa người dùng gõ nhiều
/// (`≥ TypoCorrector.realWordMinPersonalCount`) mới đóng góp độ tin cậy để phá thế hoà
/// giữa hai ứng viên hợp lệ theo đúng thói quen.
public struct PersonalUsage: Equatable, Sendable {
  /// Âm tiết (chữ thường, NFC) → số lần.
  public var words: [String: Int] {
    didSet { canonicalWords = Self.buildCanonicalWords(words) }
  }
  /// Cụm 2–4 âm tiết cách nhau một dấu cách (chữ thường, NFC) → số lần.
  public var phrases: [String: Int] {
    didSet { rebuildPhraseIndexes() }
  }
  /// Âm tiết (NFC) → các âm tiết người dùng gõ ngay sau nó ≥ `TypoCorrector.realWordMinPersonalCount`
  /// lần (cụm 2 âm tiết).
  public private(set) var habitualNext: [String: [String]] = [:]

  /// Chỉ mục theo khoá chuẩn không phân biệt dấu cũ/mới (`hòa` ≡ `hoà`, `khỏe` ≡ `khoẻ`):
  /// cộng dồn các biến thể cùng âm tiết / cùng cụm để không phân mảnh thói quen.
  private var canonicalWords: [String: Int] = [:]
  private var canonicalPhrases: [String: Int] = [:]
  private var canonicalHabitualNext: [String: [String]] = [:]

  var hasWords: Bool { !canonicalWords.isEmpty }
  var hasPhrases: Bool { !canonicalPhrases.isEmpty }

  public init(words: [String: Int] = [:], phrases: [String: Int] = [:]) {
    self.words = words
    self.phrases = phrases
    self.canonicalWords = Self.buildCanonicalWords(words)
    rebuildPhraseIndexes()
  }

  /// Số lần gõ âm tiết (không phân biệt dấu cũ/mới, hoa/thường, NFC/NFD).
  public func wordCount(_ word: String) -> Int {
    guard !canonicalWords.isEmpty else { return 0 }
    let key = VietnameseSyllableKey.lookupKey(word)
    guard !key.isEmpty else { return 0 }
    return canonicalWords[key] ?? 0
  }

  /// Tra nhanh khi caller đã chuẩn hoá sẵn `VietnameseSyllableKey.lookupKey`.
  func wordCount(forCanonicalKey key: String) -> Int {
    guard !canonicalWords.isEmpty, !key.isEmpty else { return 0 }
    return canonicalWords[key] ?? 0
  }

  /// Số lần gõ cụm 2–4 âm tiết (không phân biệt dấu cũ/mới, hoa/thường, NFC/NFD).
  public func phraseCount(_ words: [String]) -> Int {
    guard !canonicalPhrases.isEmpty, words.count >= 2 else { return 0 }
    let key = VietnameseSyllableKey.phraseLookupKey(words)
    guard !key.isEmpty else { return 0 }
    return canonicalPhrases[key] ?? 0
  }

  func phraseCount(key1: String, key2: String) -> Int {
    guard !canonicalPhrases.isEmpty else { return 0 }
    var key = key1
    key.append(" ")
    key.append(key2)
    return canonicalPhrases[key] ?? 0
  }

  func phraseCount(key1: String, key2: String, key3: String) -> Int {
    guard !canonicalPhrases.isEmpty else { return 0 }
    var key = ""
    key.reserveCapacity(key1.utf8.count + key2.utf8.count + key3.utf8.count + 2)
    key.append(key1)
    key.append(" ")
    key.append(key2)
    key.append(" ")
    key.append(key3)
    return canonicalPhrases[key] ?? 0
  }

  func phraseCount(key1: String, key2: String, key3: String, key4: String) -> Int {
    guard !canonicalPhrases.isEmpty else { return 0 }
    var key = ""
    key.reserveCapacity(key1.utf8.count + key2.utf8.count + key3.utf8.count + key4.utf8.count + 3)
    key.append(key1)
    key.append(" ")
    key.append(key2)
    key.append(" ")
    key.append(key3)
    key.append(" ")
    key.append(key4)
    return canonicalPhrases[key] ?? 0
  }

  /// Số lần gõ các cụm 2 / 3 / 4 âm tiết kết thúc bằng `wordKey` sau `contextKeys` (cũ → mới,
  /// tối đa 3 từ). Dùng chung cho `TypoCorrector.rank` và `realWordPhraseCorrection`.
  func contextPhraseCounts(
    contextKeys: [String], wordKey: String
  ) -> (bi: Int, tri: Int, quad: Int) {
    let n = contextKeys.count
    guard !canonicalPhrases.isEmpty, n >= 1 else { return (0, 0, 0) }
    let bi = phraseCount(key1: contextKeys[n - 1], key2: wordKey)
    let tri = n >= 2 ? phraseCount(key1: contextKeys[n - 2], key2: contextKeys[n - 1], key3: wordKey) : 0
    let quad = n >= 3
      ? phraseCount(key1: contextKeys[n - 3], key2: contextKeys[n - 2], key3: contextKeys[n - 1], key4: wordKey)
      : 0
    return (bi, tri, quad)
  }

  /// Các âm tiết người dùng hay gõ ngay sau `prev` (≥ `realWordMinPersonalCount` lần),
  /// tra không phân biệt dấu cũ/mới.
  public func habitualNextWords(after prev: String) -> [String]? {
    let key = VietnameseSyllableKey.lookupKey(prev)
    guard !key.isEmpty else { return nil }
    return canonicalHabitualNext[key]
  }

  private mutating func rebuildPhraseIndexes() {
    var canonPhrases: [String: Int] = [:]
    canonPhrases.reserveCapacity(phrases.count)
    var bigramDisplayByCanon: [String: (firstKey: String, firstDisplay: String, secondDisplay: String, bestCount: Int)] = [:]
    bigramDisplayByCanon.reserveCapacity(phrases.count / 2)
    var exactNext: [String: Set<String>] = [:]
    var keyCache: [Substring: String] = [:]
    keyCache.reserveCapacity(min(4096, phrases.count))
    var partKeys: [String] = []
    partKeys.reserveCapacity(4)
    var rawParts: [Substring] = []
    rawParts.reserveCapacity(4)

    for (phrase, count) in phrases where count > 0 {
      partKeys.removeAll(keepingCapacity: true)
      rawParts.removeAll(keepingCapacity: true)
      for raw in phrase.split(separator: " ") {
        let key: String
        if let cached = keyCache[raw] {
          key = cached
        } else {
          let computed = VietnameseSyllableKey.lookupKey(raw)
          keyCache[raw] = computed
          key = computed
        }
        if !key.isEmpty {
          partKeys.append(key)
          rawParts.append(raw)
        }
      }
      guard partKeys.count >= 2 else { continue }

      var canonKey = partKeys[0]
      for i in 1..<partKeys.count {
        canonKey.append(" ")
        canonKey.append(partKeys[i])
      }
      canonPhrases[canonKey, default: 0] += count

      if partKeys.count == 2 {
        let firstKey = partKeys[0]
        let firstDisplay = String(rawParts[0]).nfcDictionaryToken
        let secondDisplay = String(rawParts[1]).nfcDictionaryToken
        if let existing = bigramDisplayByCanon[canonKey] {
          if count > existing.bestCount
            || (count == existing.bestCount
                && (secondDisplay < existing.secondDisplay
                    || (secondDisplay == existing.secondDisplay && firstDisplay < existing.firstDisplay))) {
            bigramDisplayByCanon[canonKey] = (firstKey, firstDisplay, secondDisplay, count)
          }
        } else {
          bigramDisplayByCanon[canonKey] = (firstKey, firstDisplay, secondDisplay, count)
        }
        if count >= TypoCorrector.realWordMinPersonalCount {
          exactNext[firstDisplay, default: []].insert(secondDisplay)
        }
      }
    }

    var canonNext: [String: Set<String>] = [:]
    for (canonKey, info) in bigramDisplayByCanon {
      if (canonPhrases[canonKey] ?? 0) >= TypoCorrector.realWordMinPersonalCount {
        canonNext[info.firstKey, default: []].insert(info.secondDisplay)
        exactNext[info.firstDisplay, default: []].insert(info.secondDisplay)
      }
    }

    self.canonicalPhrases = canonPhrases
    self.canonicalHabitualNext = canonNext.mapValues { $0.sorted() }
    self.habitualNext = exactNext.mapValues { $0.sorted() }
  }

  private static func buildCanonicalWords(_ words: [String: Int]) -> [String: Int] {
    var out: [String: Int] = [:]
    out.reserveCapacity(words.count)
    for (word, count) in words where count > 0 {
      let key = VietnameseSyllableKey.lookupKey(word)
      guard !key.isEmpty else { continue }
      out[key, default: 0] += count
    }
    return out
  }

  public static let empty = PersonalUsage()
}
