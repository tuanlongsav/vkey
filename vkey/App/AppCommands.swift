//
//  AppCommands.swift
//  vkey
//
//  6.0: tập lệnh điều khiển vkey từ ngoài — App Intents (Phím tắt / Shortcuts) và URL
//  `vkey://`. Chỉ có lệnh ĐỔI trạng thái, không lệnh nào đọc dữ liệu (thống kê, macro, từ điển).
//  URL scheme cần công tắc riêng (`Defaults[.urlSchemeEnabled]`, mặc định tắt) vì trang web
//  bất kỳ mở được link; Shortcuts chỉ chạy khi chính người dùng gọi nên không cần công tắc.
//

import AppKit
import Defaults
import Foundation
import os.log
import VKeyCore

private let log = OSLog(subsystem: "dev.longht.vkey", category: "AppCommands")

extension Notification.Name {
  /// `VKMenuBarLabel` nghe để gọi `openSettings` của SwiftUI (chỉ view mới có hành động này).
  static let vkeyOpenSettingsRequested = Notification.Name("vkeyOpenSettingsRequested")
}

enum AppCommand: Equatable {
  case toggleVietnamese
  case setTypingMethod(TypingMethods)
  case openSettings

  /// `vkey://toggle`, `vkey://telex`, `vkey://vni`, `vkey://settings` (không phân biệt
  /// hoa/thường; nhận cả dạng `vkey:toggle`). Lệnh lạ / scheme khác → `nil`.
  init?(url: URL) {
    guard url.scheme?.lowercased() == "vkey" else { return nil }
    let name = (url.host ?? url.path)
      .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
      .lowercased()
    switch name {
    case "toggle": self = .toggleVietnamese
    case "telex": self = .setTypingMethod(.Telex)
    case "vni": self = .setTypingMethod(.VNI)
    case "settings": self = .openSettings
    default: return nil
    }
  }
}

@MainActor
enum AppCommandCenter {
  /// Gắn ở `AppDelegate.applicationDidFinishLaunching`.
  static weak var appState: AppState?

  static func perform(_ command: AppCommand) {
    switch command {
    case .toggleVietnamese:
      guard let appState else { return }
      appState.setEnabledByUser(!appState.enabled)
    case .setTypingMethod(let method):
      appState?.setTypingMethod(method: method)
    case .openSettings:
      NotificationCenter.default.post(name: .vkeyOpenSettingsRequested, object: nil)
    }
  }

  enum URLOutcome: Equatable {
    case run(AppCommand)
    /// Công tắc `vkey://` đang tắt.
    case disabled
    case unsupported
  }

  /// Quyết định thuần cho một URL (công tắc truyền vào).
  nonisolated static func resolve(url: URL, enabled: Bool) -> URLOutcome {
    guard let command = AppCommand(url: url) else { return .unsupported }
    return enabled ? .run(command) : .disabled
  }

  /// Đường URL: chỉ chạy khi người dùng đã bật công tắc; tắt thì báo HUD cách bật.
  static func handle(url: URL) {
    switch resolve(url: url, enabled: Defaults[.urlSchemeEnabled]) {
    case .run(let command):
      perform(command)
    case .disabled:
      NoticeHUDWindow.shared.show(
        message: "Bật trong Cài đặt › Chung › Hệ thống › Cho phép lệnh vkey://.",
        title: "Lệnh vkey:// đang tắt")
    case .unsupported:
      os_log("Bỏ qua URL không hỗ trợ", log: log, type: .info)
    }
  }

  /// Nhận Apple Event `GetURL` (đặt sau khi SwiftUI dựng xong để không bị ghi đè).
  static func installURLHandler() {
    NSAppleEventManager.shared().setEventHandler(
      URLEventReceiver.shared,
      andSelector: #selector(URLEventReceiver.handle(_:withReplyEvent:)),
      forEventClass: AEEventClass(kInternetEventClass),
      andEventID: AEEventID(kAEGetURL))
  }
}

final class URLEventReceiver: NSObject {
  static let shared = URLEventReceiver()

  @objc func handle(_ event: NSAppleEventDescriptor, withReplyEvent reply: NSAppleEventDescriptor) {
    guard let string = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
          let url = URL(string: string)
    else { return }
    Task { @MainActor in AppCommandCenter.handle(url: url) }
  }
}
