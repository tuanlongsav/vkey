//
//  ReplacementSender.swift
//  vkey
//

import Foundation
import VKeyCore

/// Chỗ phát DUY NHẤT của đường gõ: mọi lần thay chữ trên màn hình (kể cả trả phím thô
/// bằng ⌥⌫) đi qua đây. Chọn chiến lược gửi theo app đang gõ và trục của `EmitPlan`.
enum ReplacementSender {
  /// Điểm gọi DUY NHẤT tới `EventSimulator.sendReplacement` trong toàn bộ `vkey/`.
  /// Trục NFC/NFD xuống transport đọc từ chính `replacement` đã đếm ra số backspace.
  static func send(_ replacement: EmitPlan.Replacement, activeApp: String) {
    let backspaceCount = replacement.backspaceCount
    let diffChars = replacement.diffChars
    let strategy = effectiveStrategy(
      plan: replacement.plan,
      backspaceCount: backspaceCount,
      diffCharCount: diffChars.count,
      activeApp: activeApp
    )
    EventSimulator.sendReplacement(
      backspaceCount: backspaceCount,
      diffChars: diffChars,
      strategy: strategy,
      normalizeToNFC: replacement.plan.usesNFC
    )
  }

  /// Trả phím thô ở phím kết từ khi không gửi bằng AX: xoá cả từ bằng ⌥⌫ rồi gõ lại
  /// `target` (đã gồm ký tự kết từ nếu nuốt), theo trục của `plan`.
  static func retypeWholeWord(_ target: String, plan: EmitPlan) {
    let source = EventSimulator.privateEventSource()
    let typed = plan.usesNFC
      ? target.precomposedStringWithCanonicalMapping
      : target
    EventSimulator.simulationQueueAsync {
      EventSimulator.sendOptionBackspace(source: source)
      usleep(10_000)
      EventSimulator.sendString(typed, source: source)
    }
  }

  /// Quyết định chiến lược gửi phím cho một lần thay thế.
  /// Nhánh `bs <= 1 && diff <= 1 → .batch` giữ nguyên để tránh race "push" → "pussh",
  /// trừ các app trong `keepsCushionOnSmallDiffs` (Plume/Messenger hoặc user tự chọn mode).
  static func effectiveStrategy(
    plan: EmitPlan,
    backspaceCount: Int,
    diffCharCount: Int,
    activeApp: String
  ) -> SendingStrategy {
    let appStrategy = AppCompatibilityRegistry.getStrategy(for: activeApp)

    if sendsViaAXDirect(plan, activeApp: activeApp) {
      return .axDirect
    }
    if backspaceCount <= 1 && diffCharCount <= 1 {
      if AppCompatibilityRegistry.keepsCushionOnSmallDiffs(
        bundleId: activeApp, userMode: AppCompatibilityRegistry.userSendingMode(for: activeApp))
      {
        return appStrategy
      }
      return .batch
    }
    return appStrategy
  }

  /// Được thay chữ lùi qua dấu cách vào từ đã xuống (sửa ngược theo cụm): chỉ khi gửi
  /// bằng phím xoá + gõ lại thật. Không với `axDirect` (Spotlight, omnibox — giá trị ô có thể
  /// đã bị app đổi / gợi ý chèn) và không ở terminal (dòng lệnh, lời nhắc có thể đã chạy).
  static func allowsMultiWordRewrite(_ plan: EmitPlan, activeApp: String) -> Bool {
    !sendsViaAXDirect(plan, activeApp: activeApp)
      && !AppCompatibilityRegistry.isTerminalApp(activeApp)
  }

  static func sendsViaAXDirect(_ plan: EmitPlan, activeApp: String) -> Bool {
    if case .axDirect = AppCompatibilityRegistry.getStrategy(for: activeApp) { return true }
    return plan.fieldIsBrowserChrome
  }
}
