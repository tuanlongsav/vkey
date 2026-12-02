//
//  ConfigurationStepView.swift
//  vkey
//
//  Onboarding bước 3: Cấu hình.
//

import Cocoa
import Defaults
import SwiftUI
import VKeyCore

// MARK: - Step 3: Configuration

struct ConfigurationStepView: View {
  static func toggleHotkeyLine(mask: Int) -> String {
    let glyphs = formatModifierMask(mask)
    return glyphs.isEmpty
      ? "Phím tắt đổi VI/EN: chưa đặt"
      : "Phím tắt đổi VI/EN: \(glyphs)"
  }

  @ObservedObject var viewModel: OnboardingViewModel
  let appState: AppState

  var body: some View {
    VStack(spacing: 20) {
      HStack {
        Text("Hoàn tất cài đặt")
          .font(VK.Font.sans(28, .semibold))
        Spacer()
        Text("Bước 3/4")
          .font(VK.Font.sans(16))
          .foregroundColor(VK.Color.fg2)
      }
      .padding(.horizontal, 48)
      .padding(.top, 24)

      HStack(spacing: 14) {
        Image(systemName: "checkmark.circle.fill")
          .font(VK.Font.icon(44, .regular))
          .foregroundColor(VK.Color.success)

        VStack(alignment: .leading, spacing: 4) {
          Text("Đã cấp quyền thành công!")
            .font(VK.Font.sans(17, .semibold))
          Text("Hãy chọn kiểu gõ và tuỳ chọn khác.")
            .font(VK.Font.sans(16))
            .foregroundColor(VK.Color.fg2)
        }
      }
      .padding(20)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(VK.Color.success.opacity(0.1))
      .cornerRadius(12)
      .padding(.horizontal, 48)

      VStack(alignment: .leading, spacing: 14) {
        Text("Chọn kiểu gõ:")
          .font(VK.Font.sans(18, .semibold))

        HStack(spacing: 12) {
          TypingMethodCard(
            method: .Telex,
            isSelected: viewModel.selectedMethod == .Telex,
            action: { viewModel.selectedMethod = .Telex }
          )

          TypingMethodCard(
            method: .VNI,
            isSelected: viewModel.selectedMethod == .VNI,
            action: { viewModel.selectedMethod = .VNI }
          )
        }
      }
      .padding(.horizontal, 48)

      VStack(alignment: .leading, spacing: 18) {
        Text("Tuỳ chọn:")
          .font(VK.Font.sans(18, .semibold))

        Toggle(isOn: $viewModel.launchAtLogin) {
          HStack {
            Image(systemName: "power")
              .frame(width: 24)
            // Đã sửa typo cỡ chữ 26pt → 16pt cho đồng bộ với các dòng xung quanh.
            Text("Khởi động cùng máy tính")
              .font(VK.Font.sans(16))
          }
        }
        .toggleStyle(.vk)
      }
      .padding(.horizontal, 48)

      HStack(spacing: 14) {
        Image(systemName: "command")
          .font(VK.Font.icon(16, .regular))
          .foregroundColor(VK.Color.brand)

        VStack(alignment: .leading, spacing: 3) {
          Text(Self.toggleHotkeyLine(mask: Defaults[.modifierOnlyToggleHotkey]))
            .font(VK.Font.sans(16, .medium))
          Text("Nhấn + nhả 2 phím này (không kèm ký tự nào) để chuyển VN ↔ EN. Đổi trong Cài đặt nếu muốn.")
            .font(VK.Font.sans(14))
            .foregroundColor(VK.Color.fg2)
        }
        Spacer()
      }
      .padding(14)
      .background(VK.Color.subtleFill)
      .cornerRadius(8)
      .padding(.horizontal, 48)

      Spacer()

      Button {
        withAnimation { viewModel.currentStep = .removeIME }
      } label: {
        HStack {
          Text("Tiếp theo")
          Image(systemName: "arrow.right")
        }
        .frame(width: 240)
      }
      .buttonStyle(.borderedProminent)
      .controlSize(.large)

      Spacer().frame(height: 12)
    }
    .onAppear {
      NSApp.activate(ignoringOtherApps: true)
    }
  }
}
