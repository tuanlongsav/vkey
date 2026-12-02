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
    guard Defaults[.statisticsEnabled] else { return .empty }
    personalUsageLock.lock()
    let snapshot = personalUsageSnapshot
    let stale = now.timeIntervalSince(personalUsageBuiltAt) >= personalUsageRefreshInterval
    if stale { personalUsageBuiltAt = now }
    personalUsageLock.unlock()
    if stale {
      queue.async { [weak self] in self?.rebuildPersonalUsage() }
    }
    return snapshot
  }

  /// Dựng ảnh chụp ngay (đồng bộ). Dùng lúc khởi động ở nền và trong test.
  func rebuildPersonalUsageNow() {
    queue.sync { rebuildPersonalUsage() }
  }

  /// Chạy trên `queue`. Đọc mô hình từ / cụm có nghĩa (nhiều tuần, đã suy giảm).
  func rebuildPersonalUsage() {
    let usage = meaningful.personalUsage()
    personalUsageLock.lock()
    personalUsageSnapshot = usage
    personalUsageLock.unlock()
  }

  // MARK: - Từ / cụm có nghĩa

  /// Cụm có nghĩa hay dùng (điểm ≥ `minScore`), giảm dần.
  func meaningfulTopPhrases(minScore: Double = 2, limit: Int = 50) -> [WordCount] {
    queue.sync {
      meaningful.topPhrases(minScore: minScore, limit: limit)
        .map { WordCount(word: $0.phrase, count: Int($0.score.rounded())) }
    }
  }

  func removeMeaningfulEntry(_ entry: String) {
    queue.async { [weak self] in
      guard let self else { return }
      self.meaningful.remove(entry)
      self.rebuildPersonalUsage()
      self.scheduleFlush()
    }
  }

  func meaningfulUsageForExport() -> MeaningfulUsageModel {
    queue.sync { meaningful }
  }

  /// Gộp mô hình từ bản sao lưu (lấy điểm lớn hơn từng mục).
  func restoreMeaningfulUsage(_ model: MeaningfulUsageModel) {
    queue.sync {
      meaningful.merge(model)
      rebuildPersonalUsage()
      flushNow()
    }
  }
}
