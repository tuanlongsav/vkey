//
//  UsageStatistics+Meaningful.swift
//  vkey
//
//  Từ / cụm có nghĩa và tín hiệu cá nhân cho tự sửa (tách từ UsageStatistics.swift).
//

import Defaults
import Foundation
import VKeyCore

extension UsageStatistics {
  /// Tần suất các từ / cụm có nghĩa người dùng hay gõ (`MeaningfulUsageModel`, nhiều tuần),
  /// cho `TypoCorrector` xếp hạng. Chỉ gồm âm tiết / cụm mà MỌI âm tiết có trong từ điển tự
  /// sửa; không đọc từ điển cá nhân. Trả ngay ảnh chụp đang có (có thể rỗng), dựng lại ở
  /// nền khi đã cũ — an toàn gọi trên luồng event tap. Tắt thống kê → rỗng.
  func personalUsage(now: Date = Date()) -> PersonalUsage {
    guard HotPathFlags.current.statisticsEnabled else { return .empty }
    let (snapshot, stale): (PersonalUsage, Bool) = personalUsageState.withLock { state in
      let neverBuilt = state.builtAt == .distantPast
      let needsRebuild = neverBuilt
        || (state.dirty && now.timeIntervalSince(state.builtAt) >= personalUsageRefreshInterval)
      if needsRebuild {
        state.builtAt = now
        state.dirty = false
      }
      return (state.snapshot, needsRebuild)
    }
    if stale {
      queue.async { [weak self] in self?.rebuildPersonalUsage() }
    }
    return snapshot
  }

  /// Chạy trên `queue`: trả bản chụp `meaningful` có tính cả `meaningfulClause` đang mở mà
  /// KHÔNG làm đứt hay xoá `meaningfulClause` (dùng cho hàm đọc, hẹn giờ lưu 10s và dựng
  /// `personalUsageSnapshot`).
  func meaningfulSnapshotWithPendingClause() -> MeaningfulUsageModel {
    guard meaningfulClause.count >= 2 else { return meaningful }
    let dictionary = AutocorrectDictionary.shared
    if !dictionary.isLoaded { dictionary.warmUp() }
    var snapshot = meaningful
    snapshot.recordClause(meaningfulClause) { dictionary.phraseFrequency($0) }
    return snapshot
  }

  /// Chạy trên `queue`: chốt mệnh đề đang mở qua phân đoạn DP (`PhraseSegmenter.segments`).
  func commitPendingMeaningfulClause() {
    guard !meaningfulClause.isEmpty else { return }
    let clause = meaningfulClause
    meaningfulClause.removeAll()
    guard clause.count >= 2 else { return }
    let dictionary = AutocorrectDictionary.shared
    if !dictionary.isLoaded { dictionary.warmUp() }
    meaningful.recordClause(clause) { dictionary.phraseFrequency($0) }
    markPersonalUsageDirty()
  }

  /// Dựng ảnh chụp ngay (đồng bộ). Dùng lúc khởi động ở nền và trong test.
  func rebuildPersonalUsageNow() {
    queue.sync {
      rebuildPersonalUsage()
    }
  }

  /// Chạy trên `queue`. Đọc mô hình từ / cụm có nghĩa (kèm mệnh đề đang mở, không làm đứt).
  func rebuildPersonalUsage() {
    let usage = meaningfulSnapshotWithPendingClause().personalUsage()
    personalUsageState.withLock { state in
      state.snapshot = usage
      state.builtAt = Date()
      state.dirty = false
    }
  }

  func markPersonalUsageDirty() {
    personalUsageState.withLock { $0.dirty = true }
  }

  // MARK: - Từ / cụm có nghĩa

  /// Cụm có nghĩa hay dùng (điểm ≥ `minScore`), giảm dần (chỉ đọc, không cắt mệnh đề đang gõ).
  func meaningfulTopPhrases(minScore: Double = 2, limit: Int = 50) -> [WordCount] {
    queue.sync {
      meaningfulSnapshotWithPendingClause().topPhrases(minScore: minScore, limit: limit)
        .map { WordCount(word: $0.phrase, count: Int($0.score.rounded())) }
    }
  }

  func removeMeaningfulEntry(_ entry: String) {
    queue.async { [weak self] in
      guard let self else { return }
      self.commitPendingMeaningfulClause()
      self.meaningful.remove(entry)
      self.rebuildPersonalUsage()
      self.scheduleFlush()
    }
  }

  func meaningfulUsageForExport() -> MeaningfulUsageModel {
    queue.sync {
      meaningfulSnapshotWithPendingClause()
    }
  }

  /// Khôi phục mô hình từ bản sao lưu (`replace: true` ghi đè; `false` gộp lấy điểm lớn hơn).
  func restoreMeaningfulUsage(_ model: MeaningfulUsageModel, replace: Bool = false) {
    queue.sync {
      if replace {
        meaningfulClause.removeAll()
        meaningful = model
        meaningful.trimIfNeeded(force: true)
      } else {
        meaningful.merge(model)
      }
      rebuildPersonalUsage()
      flushNow()
    }
  }
}
