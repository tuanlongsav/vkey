//
//  AppIntents.swift
//  vkey
//
//  6.0: lệnh cho ứng dụng Phím tắt (Shortcuts) / Spotlight — cùng tập với `vkey://`
//  (`AppCommands.swift`). Không cần công tắc: chỉ chạy khi chính người dùng gọi.
//

import AppIntents
import VKeyCore

enum TypingMethodAppEnum: String, AppEnum {
  case telex
  case vni

  static var typeDisplayRepresentation: TypeDisplayRepresentation { "Kiểu gõ" }
  static var caseDisplayRepresentations: [TypingMethodAppEnum: DisplayRepresentation] {
    [.telex: "Telex", .vni: "VNI"]
  }

  var method: TypingMethods { self == .telex ? .Telex : .VNI }
}

struct ToggleVietnameseIntent: AppIntent {
  static var title: LocalizedStringResource { "Đổi gõ tiếng Việt / tiếng Anh" }
  static var description: IntentDescription {
    IntentDescription("Bật hoặc tắt gõ tiếng Việt trong vkey.")
  }

  @MainActor
  func perform() async throws -> some IntentResult {
    AppCommandCenter.perform(.toggleVietnamese)
    return .result()
  }
}

struct SetTypingMethodIntent: AppIntent {
  static var title: LocalizedStringResource { "Đặt kiểu gõ" }
  static var description: IntentDescription { IntentDescription("Chuyển vkey sang Telex hoặc VNI.") }

  @Parameter(title: "Kiểu gõ", default: .telex)
  var method: TypingMethodAppEnum

  static var parameterSummary: some ParameterSummary {
    Summary("Đặt kiểu gõ \(\.$method)")
  }

  @MainActor
  func perform() async throws -> some IntentResult {
    AppCommandCenter.perform(.setTypingMethod(method.method))
    return .result()
  }
}

struct OpenSettingsIntent: AppIntent {
  static var title: LocalizedStringResource { "Mở Cài đặt vkey" }
  static var openAppWhenRun: Bool { true }

  @MainActor
  func perform() async throws -> some IntentResult {
    AppCommandCenter.perform(.openSettings)
    return .result()
  }
}

struct VKeyShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: ToggleVietnameseIntent(),
      phrases: ["Đổi Việt Anh trong \(.applicationName)", "Toggle \(.applicationName)"],
      shortTitle: "Đổi Việt/Anh", systemImageName: "globe")
    AppShortcut(
      intent: SetTypingMethodIntent(),
      phrases: ["Đặt kiểu gõ \(\.$method) trong \(.applicationName)"],
      shortTitle: "Đặt kiểu gõ", systemImageName: "keyboard")
    AppShortcut(
      intent: OpenSettingsIntent(),
      phrases: ["Mở cài đặt \(.applicationName)"],
      shortTitle: "Cài đặt vkey", systemImageName: "gearshape")
  }
}
