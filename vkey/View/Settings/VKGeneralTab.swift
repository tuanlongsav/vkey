//
//  VKGeneralTab.swift
//  vkey — Tab "Chung".
//

import Defaults
import KeyboardShortcuts
import LaunchAtLogin
import SwiftUI
import VKeyCore

struct VKGeneralTab: View {
  @EnvironmentObject var appState: AppState
  @Default(.allowedZWJF) private var allowedZWJF
  @Default(.autoCapitalizeEnabled) private var autoCapitalize
  @Default(.nonLatinIMEAutoDisable) private var nonLatinAutoDisable
  @Default(.hudEnabled) private var hudEnabled
  @Default(.hudOpacityPercent) private var hudOpacity
  @Default(.autoUpdateEnabled) private var autoUpdate
  @Default(.freeMarkModeEnabled) private var freeMark
  @Default(.newStyleTonePlacement) private var newStyleTone
  @Default(.quickInitialDoubles) private var quickInitialDoubles
  @Default(.quickConsonants) private var quickConsonants
  @Default(.keepWordModifier) private var keepWordModifier
  @Default(.urlSchemeEnabled) private var urlSchemeEnabled

  private var methodBinding: Binding<TypingMethods> {
    Binding(get: { appState.typingMethod }, set: { appState.setTypingMethod(method: $0) })
  }
  private var enabledBinding: Binding<Bool> {
    Binding(get: { appState.enabled }, set: { appState.setEnabledByUser($0) })
  }

  var body: some View {
    VStack(alignment: .leading, spacing: VK.Space.s6) {
      VKSection("Bộ gõ") {
        VKRowGroup {
          heroRow
          VKRow(icon: "character.cursor.ibeam", iconColor: VK.Color.info, label: "Kiểu gõ") {
            VKSegmented(
              selection: methodBinding,
              options: [(.Telex, "Telex"), (.VNI, "VNI")])
          }
          VKRow(
            icon: "textformat.subscript", iconColor: VK.Color.gold,
            label: "Kiểu đặt dấu",
            hint: "Áp cho oa, oe, uy: chọn theo thói quen viết của bạn."
          ) {
            VKSegmented(
              selection: $newStyleTone,
              options: [(true, "hoà · thuỷ"), (false, "hòa · thủy")])
          }
        }
      }

      VKSection("Khi gõ") {
        VKRowGroup {
          VKToggleRow(
            icon: "textformat", iconColor: VK.Color.info,
            label: "Viết hoa đầu câu",
            hint: "Sau Enter, hoặc sau dấu . ! ? kèm dấu cách.",
            isOn: $autoCapitalize)
          VKToggleRow(
            icon: "globe", iconColor: VK.Color.gold,
            label: "Phụ âm z, w, j, f",
            hint: "Gõ trực tiếp phụ âm vay mượn.",
            isOn: $allowedZWJF)
          VKToggleRow(
            icon: "character.book.closed.fill", iconColor: VK.Color.ink200,
            label: "Cho phép âm tiết ngoài từ điển",
            hint: "Giữ tên riêng, tiếng dân tộc. Dấu luôn gõ được ở vị trí bất kỳ.",
            isOn: $freeMark)
          VKRow(
            icon: "lock.fill", iconColor: VK.Color.ink200,
            label: "Chạm để giữ nguyên từ",
            hint: "Chạm rồi thả phím giữa từ: khi xuống từ không kiểm chính tả, tự sửa, bung macro."
          ) {
            VKSegmented(
              selection: $keepWordModifier,
              options: [
                (KeepWordModifier.off, "Tắt"),
                (KeepWordModifier.control, "⌃"),
                (KeepWordModifier.option, "⌥"),
              ])
          }
          if appState.typingMethod == .Telex {
            VKToggleRow(
              icon: "bolt.fill", iconColor: VK.Color.brand,
              label: "Gõ tắt phụ âm đầu",
              hint: "cc→ch, gg→gi, kk→kh, nn→ng, qq→qu, pp→ph, tt→th.",
              isOn: $quickInitialDoubles)
            VKToggleRow(
              icon: "hare.fill", iconColor: VK.Color.success,
              label: "Phụ âm đầu, cuối nhanh",
              hint: "Đầu từ f→ph, j→gi. Sau nguyên âm g→ng, h→nh, k→ch. "
                + "Để gõ w→qu, bật thêm Phụ âm z, w, j, f.",
              isOn: $quickConsonants)
          }
        }
      }

      VKSection("Chuyển tiếng Việt / tiếng Anh") {
        VKRowGroup {
          VKRow(
            icon: "command", iconColor: VK.Color.ink200, label: "Phím tắt",
            hint: "Nhấn rồi thả tổ hợp phím bổ trợ (ví dụ ⇧⌥)."
          ) {
            FlexibleShortcutRecorder(name: .toggleInputMode)
              .fixedSize()
              .frame(height: 26)
          }
          VKToggleRow(
            icon: "bell.badge.fill", iconColor: VK.Color.gold,
            label: "Hiện thông báo khi chuyển",
            isOn: $hudEnabled)
          if hudEnabled {
            VKRow(label: "Độ đậm thông báo") {
              HStack(spacing: 8) {
                Text("\(hudOpacity) %")
                  .font(VK.Font.sans(12.5, .medium))
                  .foregroundStyle(VK.Color.fg2)
                  .frame(minWidth: 52, alignment: .trailing)
                  .monospacedDigit()
                Stepper("Độ đậm thông báo", value: $hudOpacity, in: 30...100, step: 5)
                  .labelsHidden()
              }
              .fixedSize()
            }
            .vkChildRow()
          }
          VKToggleRow(
            icon: "character.bubble.fill", iconColor: VK.Color.success,
            label: "Tạm dừng khi dùng bộ gõ khác",
            hint: "Nhật, Trung, Hàn: vkey nhường để tránh xung đột.",
            isOn: $nonLatinAutoDisable)
        }
      }

      VKSection("Hệ thống") {
        VKRowGroup {
          VKRow(icon: "power", iconColor: VK.Color.ink200, label: "Mở cùng macOS") {
            LaunchAtLogin.Toggle("Mở cùng macOS")
              .labelsHidden()
              .toggleStyle(.vk)
          }
          VKToggleRow(
            icon: "arrow.triangle.2.circlepath", iconColor: VK.Color.success,
            label: "Tự động cập nhật",
            hint: "Cài im lặng bản mới; tắt nếu chỉ muốn cập nhật từ menu.",
            isOn: $autoUpdate
          )
          .onChange(of: autoUpdate) { _, _ in
            Updater.applyAutomaticUpdatePreference()
          }
          VKToggleRow(
            icon: "link", iconColor: VK.Color.info,
            label: "Cho phép lệnh vkey://",
            hint: "Trang web cũng có thể mở liên kết vkey://. Công tắc này chỉ áp dụng cho liên kết.",
            isOn: $urlSchemeEnabled)
        }
      }
    }
  }

  /// Hàng chính của bộ gõ: công tắc tổng, biểu tượng lớn và dòng trạng thái.
  private var heroRow: some View {
    HStack(spacing: VK.Space.s3) {
      VKIconTile(systemName: "keyboard.fill", color: VK.Color.brand, size: 40)
      VStack(alignment: .leading, spacing: 3) {
        Text("Gõ tiếng Việt")
          .font(VK.Font.sans(15, .semibold))
          .foregroundStyle(VK.Color.fg1)
        HStack(spacing: 6) {
          Circle()
            .fill(appState.enabled ? VK.Color.success : VK.Color.fgMuted)
            .frame(width: 7, height: 7)
          Text(appState.enabled ? "Đang bật" : "Đang tắt")
            .font(.vk(.small))
            .foregroundStyle(VK.Color.fgMuted)
        }
      }
      Spacer(minLength: VK.Space.s3)
      Toggle("Gõ tiếng Việt", isOn: enabledBinding)
        .labelsHidden()
        .toggleStyle(.vk)
    }
    .padding(.horizontal, VK.Space.s4)
    .padding(.vertical, VK.Space.s3)
  }
}

extension View {
  /// Thụt lề hàng phụ thuộc vào hàng công tắc ngay phía trên (không biểu tượng).
  func vkChildRow() -> some View { padding(.leading, 38) }
}
