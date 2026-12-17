//
//  SuggestionService.swift
//  vkey
//
//  Spelling suggestion engine. Combines Levenshtein distance with simple
//  phonetic heuristics over the Vietnamese lexicon. Extracted from
//  InputProcessor.swift in 1.5.0.
//

import Foundation
import VKeyCore

final class SuggestionService {
  static let shared = SuggestionService()

  private let lexiconManager: LexiconManager

  private struct CacheKey: Equatable {
    let version: Int
    let source: LexiconSource
  }

  /// Snapshot bất biến của bảng gập dấu: chỉ giữ `uniqueByFolded` dùng trên đường gõ
  /// (bỏ hai mảng `words`/`folded` không dùng tới để tiết kiệm ~2–3 MB RAM). Đọc trên
  /// đường gõ chỉ cần 1 khoá `OSAllocatedUnfairLock` cực ngắn rồi tra ngoài khoá.
  private final class CacheSnapshot: @unchecked Sendable {
    let key: CacheKey
    /// Dạng gập dấu → từ, chỉ giữ dạng gập dấu của đúng MỘT từ (đường gõ: `uniqueFoldedMatch`).
    let uniqueByFolded: [String: String]

    init(key: CacheKey, uniqueByFolded: [String: String]) {
      self.key = key
      self.uniqueByFolded = uniqueByFolded
    }
  }

  private let snapshotBox = LockedSnapshot<CacheSnapshot?>(nil)
  /// Tuần tự hoá việc dựng bảng gập dấu (single-flight) để nhiều luồng cùng miss lúc khởi
  /// động không dựng trùng lặp cả từ điển.
  private let buildLock = NSLock()

  init(lexiconManager: LexiconManager = .shared) {
    self.lexiconManager = lexiconManager
  }

  /// Dựng sẵn bảng gập dấu ở nền lúc khởi động để lần tra đầu trên event tap không phải dựng.
  func warmUp() {
    _ = currentSnapshot()
  }

  /// Snapshot từ điển VN, cache lại theo `(version, source)` và dựng single-flight khi đổi.
  private func currentSnapshot() -> CacheSnapshot {
    let header = lexiconManager.vietnameseVersionSource()
    let headerKey = CacheKey(version: header.version, source: header.source)
    if let existing = snapshotBox.value, existing.key == headerKey {
      return existing
    }

    buildLock.lock()
    defer { buildLock.unlock() }

    let recheck = lexiconManager.vietnameseVersionSource()
    let recheckKey = CacheKey(version: recheck.version, source: recheck.source)
    if let existing = snapshotBox.value, existing.key == recheckKey {
      return existing
    }

    let meta = lexiconManager.vietnameseWordsSnapshotWithMeta()
    let key = CacheKey(version: meta.version, source: meta.source)
    let words = meta.words
    var unique: [String: String] = [:]
    unique.reserveCapacity(words.count / 3)
    var ambiguous: Set<String> = []
    ambiguous.reserveCapacity(words.count / 3)

    for word in words {
      let f = word.vietnameseFolded
      if !ambiguous.contains(f) {
        if unique.updateValue(word, forKey: f) != nil {
          unique[f] = nil
          ambiguous.insert(f)
        }
      }
    }

    let next = CacheSnapshot(key: key, uniqueByFolded: unique)
    let latest = lexiconManager.vietnameseVersionSource()
    let latestKey = CacheKey(version: latest.version, source: latest.source)
    if key == latestKey {
      snapshotBox.mutate { current in
        if current?.key != key {
          current = next
        }
      }
    }
    return next
  }

  /// Từ duy nhất của từ điển VN có cùng dạng gập dấu với `word` (`nil` khi không có hoặc
  /// nhiều từ). Tương đương `CommitPolicy.uniqueConfidentSuggestion(suggest(word:))` — điểm
  /// ≥ 0.88 chỉ đạt khi khoảng cách Levenshtein bằng 0 (khoảng cách 1 tối đa 0.5 + 0.2) —
  /// nhưng là một lần tra bảng băm thay vì quét cả từ điển. Đường gõ dùng hàm này.
  func uniqueFoldedMatch(for word: String) -> String? {
    let queryFolded = word.normalizedDictionaryToken.vietnameseFolded
    guard !queryFolded.isEmpty else { return nil }
    return currentSnapshot().uniqueByFolded[queryFolded]
  }

  /// Gợi ý chính tả tiếng Việt cho `word` (từ điển VN đang dùng), xếp hạng Levenshtein trên
  /// cả từ điển. Không còn trên đường gõ (6.0: `uniqueFoldedMatch`); giữ làm bản đối chiếu
  /// nên dựng cục bộ thay vì giữ mảng chết trong `CacheSnapshot`.
  func suggest(word: String, limit: Int = 5) -> [SuggestionCandidate] {
    let query = word.normalizedDictionaryToken
    guard !query.isEmpty, limit > 0 else { return [] }

    let queryFolded = query.vietnameseFolded
    guard !queryFolded.isEmpty else { return [] }

    let words = lexiconManager.vietnameseWordsSnapshot()
    let candidates = words
      .map { candidate -> SuggestionCandidate in
        let foldedCandidate = candidate.vietnameseFolded
        let distance = StringDistance.levenshtein(queryFolded, foldedCandidate)
        let prefixBonus: Double = queryFolded.first == foldedCandidate.first ? 0.12 : 0
        let suffixBonus: Double = queryFolded.last == foldedCandidate.last ? 0.08 : 0
        let lengthPenalty = abs(queryFolded.count - foldedCandidate.count) > 2 ? 0.08 : 0
        let baseScore = 1.0 / Double(distance + 1)
        let score = max(0, min(1, baseScore + prefixBonus + suffixBonus - lengthPenalty))
        return SuggestionCandidate(word: candidate, score: score)
      }
      .filter { $0.score >= 0.24 }
      .sorted {
        if abs($0.score - $1.score) > 0.0001 {
          return $0.score > $1.score
        }
        return $0.word < $1.word
      }

    return Array(candidates.prefix(limit))
  }
}
