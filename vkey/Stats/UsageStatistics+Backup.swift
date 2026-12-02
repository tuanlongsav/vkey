//
//  UsageStatistics+Backup.swift
//  vkey
//
//  Chẩn đoán, xuất và khôi phục sao lưu (tách từ UsageStatistics.swift).
//

import Foundation
import os.log

private let log = OSLog(subsystem: "dev.longht.vkey", category: "UsageStatistics")

extension UsageStatistics {
  func diagnosticReport() -> String {
    queue.sync { store.diagnosticReport(current: counters) }
  }

  func allWeekBucketsForExport() -> [WeekBucketExport] {
    queue.sync {
      rotateIfNeeded()
      return store.allWeekBucketsForExport(current: counters)
    }
  }

  @discardableResult
  func restoreFromBackup(_ buckets: [WeekBucketExport]) -> Int {
    queue.sync {
      var restored = 0
      let currentId = WeekId.current()
      for bucket in buckets {
        guard WeekId.isValid(bucket.weekId) else {
          os_log("UsageStatistics.restoreFromBackup: bỏ qua weekId không hợp lệ %{public}@",
                 log: log, type: .error, bucket.weekId)
          continue
        }
        if bucket.weekId == currentId {
          counters = bucket
          flushNow()
          restored += 1
        } else if store.writeClosedWeekBucket(bucket) {
          restored += 1
        }
      }
      return restored
    }
  }
}
