//
//  RunningAppsLookup.swift
//  vkey
//
//  Tiện ích tra cứu app đang chạy / đã cài trên macOS (tên hiển thị, icon, bundle ID),
//  tách khỏi `VKAppIdentityRow.swift` để tách tầng Platform khỏi SwiftUI DesignSystem.
//

import AppKit
import Foundation

struct RunningAppInfo: Identifiable {
  let id: String
  let bundleId: String
  let displayName: String
  let icon: NSImage?
}

enum RunningAppsLookup {
  /// Danh sách app thường đang chạy (trừ chính vkey), xếp theo tên.
  static func regularRunningApps() -> [RunningAppInfo] {
    let vkeyId = Bundle.main.bundleIdentifier ?? ""
    return NSWorkspace.shared.runningApplications
      .filter { $0.activationPolicy == .regular }
      .compactMap { app -> RunningAppInfo? in
        guard let id = app.bundleIdentifier, id != vkeyId else { return nil }
        return RunningAppInfo(
          id: id,
          bundleId: id,
          displayName: app.localizedName ?? id,
          icon: app.icon
        )
      }
      .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
  }

  /// Tên hiển thị thân thiện cho một bundle ID (ưu tiên app đang chạy, rồi tới Bundle trên đĩa).
  static func displayName(for bundleId: String) -> String {
    if let running = NSWorkspace.shared.runningApplications.first(where: {
      $0.bundleIdentifier == bundleId
    }), let name = running.localizedName {
      return name
    }
    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId),
      let bundle = Bundle(url: url)
    {
      if let name = bundle.localizedInfoDictionary?["CFBundleDisplayName"] as? String {
        return name
      }
      if let name = bundle.infoDictionary?["CFBundleName"] as? String {
        return name
      }
      return url.lastPathComponent.replacingOccurrences(of: ".app", with: "")
    }
    return bundleId.components(separatedBy: ".").last ?? bundleId
  }

  /// Icon của ứng dụng theo bundle ID (nếu cài trên máy).
  static func icon(for bundleId: String) -> NSImage? {
    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
      return NSWorkspace.shared.icon(forFile: url.path)
    }
    return nil
  }
}
