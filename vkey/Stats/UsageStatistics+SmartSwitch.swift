//
//  UsageStatistics+SmartSwitch.swift
//  vkey
//
//  Smart Switch: ghi nhận lần kích hoạt và tự học (tách từ UsageStatistics.swift).
//

import Defaults
import Foundation

extension UsageStatistics {
  func recordSmartSwitchFire(toApp: String?) {
    guard HotPathFlags.current.statisticsEnabled else { return }
    queue.async { [weak self] in
      guard let self else { return }
      self.rotateIfNeeded()
      self.counters.smartSwitchFires += 1
      if let app = toApp {
        self.counters.appCounts[app, default: 0] += 1
      }
      self.phraseTracker.resetAll()
      self.commitPendingMeaningfulClause()
      self.scheduleFlush()
    }
  }

  func computeSmartSwitchAutoLearn() -> [String: AppSmartSwitchState] {
    queue.sync { SmartSwitchLearner.computeAutoLearn(from: counters) }
  }
}
