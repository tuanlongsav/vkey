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
      cachedVnVersion = version
    }
    return (cachedCandidates, cachedFolded)
  }

  /// Gợi ý chính tả tiếng Việt cho `word` (từ điển VN đang dùng).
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
