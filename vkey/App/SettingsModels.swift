//
//  SettingsModels.swift
//  vkey
//
//  Domain models persisted via Defaults (personal dictionary suggestions, Smart
//  Switch, and per-app sending mode). `Macro` / `RestorePolicy` live in `VKeyCore` (`Input/`);
//  their `Defaults.Serializable` conformances are in `App/Setting.swift`.
//

import Defaults
import Foundation
import VKeyCore

/// Đề xuất pending để bổ sung vào personal dictionary (1.6.0+).
struct PendingDictSuggestion: Codable, Hashable, Identifiable, Defaults.Serializable {
  enum Kind: String, Codable {
    case allow  // gợi ý vào userAllowWords (raw tiếng Anh user gõ nhiều)
    case keep   // gợi ý vào userKeepWords (giữ nguyên tiếng Việt)
  }

  var id: String { kind.rawValue + "_" + word.lowercased() }
  var word: String
  var count: Int
  var kind: Kind
  var suggestedAt: Date
}

// MARK: - Smart Switch 3-state (1.7.0+)

/// Trạng thái Smart Switch per-app.
enum AppSmartSwitchState: String, CaseIterable, Codable, Defaults.Serializable {
  case disabled         // Không sử dụng vkey trong app này (bộ gõ TẮT)
  case vietnameseMode   // Sử dụng vkey, gõ Tiếng Việt
  case englishMode      // Sử dụng vkey, gõ Tiếng Anh (output passthrough)

  var displayName: String {
    switch self {
    case .disabled: return "Không sử dụng vkey"
    case .vietnameseMode: return "Tiếng Việt"
    case .englishMode: return "Tiếng Anh"
    }
  }

  var shortLabel: String {
    switch self {
    case .disabled: return "Tắt"
    case .vietnameseMode: return "🇻🇳 VN"
    case .englishMode: return "🇺🇸 EN"
    }
  }

  var enablesVietnamese: Bool { self == .vietnameseMode }
}

/// Nguồn gốc cài đặt — phân biệt user thủ công vs auto-learn từ stats.
enum AppSmartSwitchSource: String, CaseIterable, Codable, Defaults.Serializable {
  case user        // 👤 User set thủ công (override auto-learn)
  case autoLearn   // 🤖 Do "Tự học từ Thống kê" ghi

  var displayName: String {
    switch self {
    case .user: return "Người dùng đặt"
    case .autoLearn: return "Tự động học"
    }
  }
}

/// Cách gửi phím do người dùng chọn cho một app, đè lên bảng dựng sẵn.
enum AppSendingMode: String, CaseIterable, Codable, Defaults.Serializable {
  case fast
  case paced
  case stepByStep

  var label: String {
    switch self {
    case .fast: return "Nhanh"
    case .paced: return "Có nhịp nghỉ"
    case .stepByStep: return "Từng phím"
    }
  }
}

/// Cấu hình Smart Switch per-app. User setting (`source == .user`) luôn ưu tiên hơn `autoLearn`.
struct AppSmartSwitchConfig: Codable, Hashable, Defaults.Serializable {
  var state: AppSmartSwitchState
  var source: AppSmartSwitchSource
  var lastModified: Date

  init(state: AppSmartSwitchState, source: AppSmartSwitchSource, lastModified: Date = Date()) {
    self.state = state
    self.source = source
    self.lastModified = lastModified
  }
}

// MARK: - Input Status Subtitle Formatting

/// Định dạng thống nhất dòng phụ đề trạng thái VI/EN dùng chung giữa
/// `ToggleHUDWindow` (đo kích thước), `ToggleHUDView` và `VKMenuPanel`.
enum InputStatusFormatting {
  static let hudDisabledSubtitle = "vkey tạm tắt"
  static let menuDisabledSubtitle = "Bộ gõ tạm tắt"
  static let remoteDesktopStandAsideSubtitle = "Đứng ngoài · máy kia lo việc gõ"

  static func vietnameseSubtitle(
    typingMethod: TypingMethods,
    newStyleTonePlacement: Bool
  ) -> String {
    let style = newStyleTonePlacement ? "Kiểu mới" : "Kiểu cũ"
    return "\(typingMethod.rawValue) · \(style)"
  }

  static func hudSubtitle(
    isEnabled: Bool,
    typingMethod: TypingMethods,
    newStyleTonePlacement: Bool
  ) -> String {
    isEnabled
      ? vietnameseSubtitle(typingMethod: typingMethod, newStyleTonePlacement: newStyleTonePlacement)
      : hudDisabledSubtitle
  }

  static func menuSubtitle(
    isEnabled: Bool,
    remoteDesktopStandAside: Bool,
    typingMethod: TypingMethods,
    newStyleTonePlacement: Bool
  ) -> String {
    if remoteDesktopStandAside { return remoteDesktopStandAsideSubtitle }
    return isEnabled
      ? vietnameseSubtitle(typingMethod: typingMethod, newStyleTonePlacement: newStyleTonePlacement)
      : menuDisabledSubtitle
  }
}
