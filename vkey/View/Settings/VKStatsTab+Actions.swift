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
      defaultFileName: "vkey-backup.json",
      encoder: .statsIndented)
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
      let exported = try UserDataMigration.loadFrom(url)
      let alert = Alerts.make(
        title: "Nhập dữ liệu cá nhân?",
        message: """
        Chọn "Gộp" để giữ danh sách hiện tại và bổ sung từ tệp, hoặc "Thay thế" để ghi đè toàn bộ \
        cài đặt, macro, từ điển cá nhân và thống kê bằng nội dung tệp sao lưu.
        """,
        style: .informational,
        buttons: ["Gộp (khuyên dùng)", "Thay thế", "Huỷ"])
      let response = alert.runModal()
      guard response == .alertFirstButtonReturn || response == .alertSecondButtonReturn else {
        return
      }
      let replaceLists = (response == .alertSecondButtonReturn)
      let changes = UserDataMigration.importExport(exported, replaceLists: replaceLists)
      appState.syncFromDefaults()
      refresh()
      backupStatus = changes.isEmpty
        ? "Dữ liệu trùng khớp, không có thay đổi nào."
        : "Đã nhập dữ liệu (\(changes.count) mục thay đổi)."
    } catch {
      backupStatus = "Lỗi nhập: \(error.localizedDescription)"
    }
  }
}
