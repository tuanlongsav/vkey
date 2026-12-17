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
  func restoreFromBackup(_ buckets: [WeekBucketExport], replace: Bool = true) -> Int {
    queue.sync {
      rotateIfNeeded()
      var restored = 0
      var wroteClosedWeek = false
      let currentId = WeekId.current()
      for bucket in buckets {
        guard WeekId.isValid(bucket.weekId) else {
          os_log("UsageStatistics.restoreFromBackup: bỏ qua weekId không hợp lệ %{public}@",
                 log: log, type: .error, bucket.weekId)
          continue
        }
        if bucket.weekId == currentId {
          if replace {
            counters = bucket
          } else {
            counters.merge(bucket)
          }
          trimCurrentCounters()
          flushNow()
          restored += 1
        } else {
          var toWrite = bucket
          if !replace, let existing = store.readClosedWeekBucket(weekId: bucket.weekId) {
            var merged = existing
            merged.merge(bucket)
            toWrite = merged
          }
          if store.writeClosedWeekBucket(toWrite) {
            wroteClosedWeek = true
            restored += 1
          }
        }
      }
      if wroteClosedWeek {
        store.pruneOldWeeks()
      }
      return restored
    }
  }
}
