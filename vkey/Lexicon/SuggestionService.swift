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

  // L6: cache mảng snapshot từ điển thay vì copy cả Set → Array mỗi lần gọi.
  // Invalidate theo version từ điển. Lock để an toàn nếu gọi từ nhiều thread.
  private let cacheLock = NSLock()
  private var cachedCandidates: [String] = []
  /// `vietnameseFolded` của từng mục `cachedCandidates` (cùng chỉ số) — trước
  /// đây gập dấu lại cho CẢ từ điển (~9k từ, mỗi từ hai `replacingOccurrences`
  /// + `folding`) ở mỗi lần gợi ý.
  private var cachedFolded: [String] = []
  /// Dạng gập dấu → từ, chỉ giữ dạng gập dấu của đúng MỘT từ (đường gõ: `uniqueFoldedMatch`).
  private var cachedUniqueByFolded: [String: String] = [:]
  private var cachedVnVersion: Int = Int.min

  init(lexiconManager: LexiconManager = .shared) {
    self.lexiconManager = lexiconManager
  }

  /// Snapshot từ điển VN, cache lại và chỉ dựng lại khi version đổi.
  private func candidateSnapshot() -> (words: [String], folded: [String]) {
    let version = lexiconManager.snapshotVersions().vn
    cacheLock.lock()
    defer { cacheLock.unlock() }
    if version != cachedVnVersion {
      cachedCandidates = lexiconManager.vietnameseWordsSnapshot()
      cachedFolded = cachedCandidates.map(\.vietnameseFolded)
      var unique: [String: String] = [:]
      var ambiguous: Set<String> = []
      for (word, folded) in zip(cachedCandidates, cachedFolded) where !ambiguous.contains(folded) {
        if unique.updateValue(word, forKey: folded) != nil {
          unique[folded] = nil
          ambiguous.insert(folded)
        }
      }
      cachedUniqueByFolded = unique
      cachedVnVersion = version
    }
    return (cachedCandidates, cachedFolded)
  }

  /// Từ duy nhất của từ điển VN có cùng dạng gập dấu với `word` (`nil` khi không có hoặc
  /// nhiều từ). Tương đương `CommitPolicy.uniqueConfidentSuggestion(suggest(word:))` — điểm
  /// ≥ 0.88 chỉ đạt khi khoảng cách Levenshtein bằng 0 (khoảng cách 1 tối đa 0.5 + 0.2) —
  /// nhưng là một lần tra bảng băm thay vì quét cả từ điển. Đường gõ dùng hàm này.
  func uniqueFoldedMatch(for word: String) -> String? {
    let queryFolded = word.normalizedDictionaryToken.vietnameseFolded
    guard !queryFolded.isEmpty else { return nil }
    _ = candidateSnapshot()
    cacheLock.lock()
    defer { cacheLock.unlock() }
    return cachedUniqueByFolded[queryFolded]
  }

  /// Gợi ý chính tả tiếng Việt cho `word` (từ điển VN đang dùng), xếp hạng Levenshtein trên
  /// cả từ điển. Không còn trên đường gõ (6.0: `uniqueFoldedMatch`); giữ làm bản đối chiếu.
  func suggest(word: String, limit: Int = 5) -> [SuggestionCandidate] {
    let query = word.normalizedDictionaryToken
    guard !query.isEmpty, limit > 0 else { return [] }

    let queryFolded = query.vietnameseFolded
    guard !queryFolded.isEmpty else { return [] }

    let snapshot = candidateSnapshot()
    let candidates = zip(snapshot.words, snapshot.folded)
      .map { candidate, foldedCandidate -> SuggestionCandidate in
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
