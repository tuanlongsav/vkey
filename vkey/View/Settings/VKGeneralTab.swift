//
//  VKGeneralTab.swift
//  vkey — Tab "Chung".
//

import Defaults
import KeyboardShortcuts
import LaunchAtLogin
import SwiftUI

struct VKGeneralTab: View {
  @EnvironmentObject var appState: AppState
  @Default(.allowedZWJF) private var allowedZWJF
  @Default(.autoTypoCorrection) private var autoTypo
  @Default(.autoCapitalizeEnabled) private var autoCapitalize
  @Default(.nonLatinIMEAutoDisable) private var nonLatinAutoDisable
  @Default(.hudEnabled) private var hudEnabled
  @Default(.hudOpacityPercent) private var hudOpacity
  @Default(.autoUpdateEnabled) private var autoUpdate
  @Default(.freeMarkModeEnabled) private var freeMark
  @Default(.newStyleTonePlacement) private var newStyleTone

  private var methodBinding: Binding<TypingMethods> {
    Binding(get: { appState.typingMethod }, set: { appState.setTypingMethod(method: $0) })
  }
  private var enabledBinding: Binding<Bool> {
    Binding(get: { appState.enabled }, set: { appState.setEnabled(set: $0) })
  }

  var body: some View {
    VStack(alignment: .leading, spacing: VK.Space.s6) {
      VKSection("Cập nhật ứng dụng") {
        VKRowGroup {
          VKToggleRow(
            icon: "arrow.triangle.2.circlepath", iconColor: VK.Color.success,
            label: "Tự động cập nhật phiên bản mới",
            hint: "Tải và cài im lặng khi có bản mới. Sau khi cài xong, HUD thông báo phiên bản hiện tại.",
            isOn: $autoUpdate
          )
          .onChange(of: autoUpdate) { _, _ in
            Updater.applyAutomaticUpdatePreference()
          }
        }
        VKGroupHint("Tắt tùy chọn này nếu bạn chỉ muốn cập nhật thủ công qua nút Kiểm tra cập nhật trên menu bar.")
      }

      VKSection("Bộ gõ") {
        VKRowGroup {
          VKToggleRow(
            icon: "keyboard.fill", iconColor: VK.Color.brand,
            label: "Bật / Tắt gõ tiếng Việt",
            hint: "Công tắc chính của bộ gõ.", isOn: enabledBinding)
          VKRow(icon: "power", iconColor: VK.Color.ink200, label: "Tự khởi động cùng hệ thống") {
            LaunchAtLogin.Toggle { EmptyView() }
              .labelsHidden().toggleStyle(.switch).tint(VK.Color.brand)
          }
          VKRow(icon: "character.cursor.ibeam", iconColor: VK.Color.info, label: "Kiểu gõ") {
            VKSegmented(
              selection: methodBinding,
              options: [(.Telex, "Telex"), (.VNI, "VNI")])
          }
          VKToggleRow(
            icon: "globe", iconColor: VK.Color.gold,
            label: "Phụ âm z, w, j, f",
            hint: "Cho phép gõ trực tiếp các phụ âm vay mượn.",
            isOn: $allowedZWJF)
        }
      }

      VKSection("Hỗ trợ thông minh") {
        VKRowGroup {
          VKToggleRow(
            icon: "sparkles", iconColor: VK.Color.brand,
            label: "Tự động sửa lỗi gõ nhầm",
            hint: "thfi → thì · veeitj → việt · phuowgn → phương",
            isOn: $autoTypo)
          VKToggleRow(
            icon: "textformat", iconColor: VK.Color.info,
            label: "Viết hoa đầu câu",
            hint: "Sau Enter, hoặc sau dấu chấm / chấm than / chấm hỏi kèm dấu cách.",
            isOn: $autoCapitalize)
          VKToggleRow(
            icon: "character.bubble.fill", iconColor: VK.Color.success,
            label: "Tự tắt khi đổi sang bộ gõ khác",
            hint: "Khi chuyển sang IME Nhật / Trung / Hàn, vkey tạm dừng để tránh xung đột.",
            isOn: $nonLatinAutoDisable)
          VKToggleRow(
            icon: "bell.badge.fill", iconColor: VK.Color.gold,
            label: "Hiển thị thông báo khi chuyển VI / EN",
            isOn: $hudEnabled)
          if hudEnabled {
            VKRow(
              icon: "circle.lefthalf.filled", iconColor: VK.Color.brand,
              label: "Độ đậm thông báo"
            ) {
              HStack(spacing: 8) {
                Text("\(hudOpacity) %")
                  .font(.system(size: 12.5, weight: .medium, design: .rounded))
                  .foregroundStyle(VK.Color.fg2)
                  .frame(minWidth: 52, alignment: .trailing)
                  .monospacedDigit()
                Stepper("", value: $hudOpacity, in: 30...100, step: 5)
                  .labelsHidden()
              }
              .fixedSize()
            }
          }
        }
      }

      VKSection("Cấu hình nâng cao") {
        VKRowGroup {
          VKToggleRow(
            icon: "pencil.and.scribble", iconColor: VK.Color.ink200,
            label: "Cho phép âm tiết ngoài từ điển",
            hint: "Dấu luôn gõ được ở vị trí bất kỳ. Bật để bỏ kiểm tra âm tiết và giữ cả chữ không có trong từ điển (tên riêng, tiếng dân tộc).",
            isOn: $freeMark)
          VKRow(
            icon: "textformat.subscript", iconColor: VK.Color.brand,
            label: "Kiểu đặt dấu"
          ) {
            VKSegmented(
              selection: $newStyleTone,
              options: [(false, "Kiểu cũ"), (true, "Kiểu mới")])
          }
        }
        VKGroupHint(
          newStyleTone
            ? "Ví dụ kiểu mới: oà, uý, khoẻ, thuỷ"
            : "Ví dụ kiểu cũ: òa, úy, khỏe, thủy")
      }

      VKSection("Phím tắt chuyển chế độ") {
        VKRowGroup {
          VKRow(icon: "command", iconColor: VK.Color.ink200, label: "Chuyển đổi VI / EN") {
            FlexibleShortcutRecorder(name: .toggleInputMode)
              .fixedSize()
              .frame(height: 26)
          }
        }
        VKGroupHint("Nhấn & thả tổ hợp modifier (vd ⇧⌥) để chuyển nhanh giữa tiếng Việt và tiếng Anh.")
      }
    }
  }
}
