//
//  UsageStatistics+TypoLog.swift
//  vkey
//
//  Nhật ký tự sửa / hoàn tác (tách từ UsageStatistics.swift).
//

import Defaults
import Foundation

extension UsageStatistics {
  // MARK: - Nhật ký tự sửa

  struct TypoLogEntry: Equatable, Identifiable {
    let raw: String
    let corrected: String
    let count: Int
    var id: String { "\(raw)\t\(corrected)" }
  }

  static func typoLogKey(raw: String, corrected: String) -> String {
    "\(raw.lowercased())\t\(corrected.nfcDictionaryToken)"
  }

  /// Sửa ngược từ trước theo cụm: một lần tự sửa (nhật ký + bộ đếm tuần), KHÔNG đếm thêm
  /// từ — từ đó đã được đếm lúc nó xuống. ⌫ hoàn tác bớt lại qua `recordTypoUndo`.
  func recordRetroCorrection(raw: String, corrected: String) {
    guard HotPathFlags.current.statisticsEnabled, !raw.isEmpty else { return }
    queue.async { [weak self] in
      guard let self else { return }
      self.rotateIfNeeded()
      self.counters.typoCorrectionsApplied += 1
      self.counters.typoCorrectionLog[Self.typoLogKey(raw: raw, corrected: corrected), default: 0] += 1
      if self.typoBook.recordApplied(raw: raw, word: corrected) {
        self.refreshTrustedTypos()
      }
      self.scheduleFlush()
    }
  }

  /// ⌫ hoàn tác ngay sau một lần tự sửa (1 từ hoặc sửa ngược 2 từ): bớt một lần trong nhật
  /// ký và bộ đếm tuần, đồng thời phản hồi âm vào `MeaningfulUsageModel` (giảm nhẹ cụm bị từ
  /// chối và ghi nhận cụm chủ ý của người dùng nếu có).
  func recordTypoUndo(
    raw: String,
    corrected: String,
    rejectedPhrase: [String]? = nil,
    intendedPhrase: [String]? = nil
  ) {
    guard HotPathFlags.current.statisticsEnabled else { return }
    queue.async { [weak self] in
      guard let self else { return }
      self.rotateIfNeeded()
      let key = Self.typoLogKey(raw: raw, corrected: corrected)
      if let n = self.counters.typoCorrectionLog[key] {
        self.counters.typoCorrectionLog[key] = n > 1 ? n - 1 : nil
      }
      self.counters.typoCorrectionsApplied = max(0, self.counters.typoCorrectionsApplied - 1)
      if self.typoBook.recordUndone(raw: raw, word: corrected) {
        self.refreshTrustedTypos()
      }
      if rejectedPhrase != nil || intendedPhrase != nil {
        self.commitPendingMeaningfulClause()
        self.meaningful.recordCorrectionRejected(
          rejectedPhrase: rejectedPhrase,
          intendedPhrase: intendedPhrase,
          isMeaningful: { LexiconManager.shared.isMeaningfulVietnameseSyllable($0) }
        )
        self.rebuildPersonalUsage()
      }
      self.scheduleFlush()
    }
  }

  /// Nhật ký tự sửa tuần này, nhiều lần nhất trước.
  func typoCorrectionLogThisWeek() -> [TypoLogEntry] {
    queue.sync {
      rotateIfNeeded()
      return counters.typoCorrectionLog.compactMap { key, count in
        let parts = key.split(separator: "\t", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        return TypoLogEntry(raw: parts[0], corrected: parts[1], count: count)
      }
      .sorted { $0.count != $1.count ? $0.count > $1.count : $0.raw < $1.raw }
    }
  }

  func removeTypoLogEntry(raw: String, corrected: String) {
    queue.async { [weak self] in
      guard let self else { return }
      self.counters.typoCorrectionLog.removeValue(forKey: Self.typoLogKey(raw: raw, corrected: corrected))
      if self.typoBook.remove(raw: raw, word: corrected) {
        self.refreshTrustedTypos()
      }
      self.scheduleFlush()
    }
  }
}
