//
//  VKStatsTab+Actions.swift
//  vkey — Tab Thống kê & Sao lưu: hành động (xuất/nhập/xoá).
//

import AppKit
import Defaults
import SwiftUI

extension VKStatsTab {
  // MARK: - Actions

  func exportDiagnostic() {
    let report = UsageStatistics.shared.diagnosticReport()
    let url = FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent("Desktop/vkey-stats-diagnostic.txt")
    do {
      try report.write(to: url, atomically: true, encoding: .utf8)
      diagnosticStatus = "Đã lưu: \(url.lastPathComponent) (Desktop)"
    } catch {
      diagnosticStatus = "Lỗi xuất: \(error.localizedDescription)"
    }
  }

  func clearStats() {
    let alert = Alerts.make(
      title: "Xoá toàn bộ thống kê?",
      message: "Không thể hoàn tác. Các từ đã thêm vào từ điển cá nhân vẫn giữ nguyên.",
      buttons: ["Xoá", "Huỷ"])
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    UsageStatistics.shared.clearAll()
    refresh()
  }

  func exportData() {
    guard let result = FileExportService.exportJSON(
      UserDataMigration.currentExport(),
      defaultFileName: "vkey-backup.json")
    else { return }
    switch result {
    case .success:
      backupStatus = "Đã xuất dữ liệu cá nhân."
    case .failure(let error):
      backupStatus = "Lỗi xuất: \(error.localizedDescription)"
    }
  }

  func importData() {
    guard let url = FileExportService.chooseOpenURL(allowedContentTypes: [.json]) else { return }
    do {
      _ = try UserDataMigration.loadFrom(url)
      backupStatus = "Đã nhập dữ liệu. Khởi động lại app để áp dụng đầy đủ."
    } catch {
      backupStatus = "Lỗi nhập: \(error.localizedDescription)"
    }
  }
}
