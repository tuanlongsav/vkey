//
//  OnboardingSteps.swift
//  vkey
//
//  4 màn hình bước Onboarding: Chào mừng, Cấp quyền, Cấu hình, Gỡ bộ gõ cũ.
//

import Cocoa
import Defaults
import SwiftUI

// MARK: - Step 1: Welcome

struct WelcomeStepView: View {
  @ObservedObject var viewModel: OnboardingViewModel

  var body: some View {
    VStack(spacing: 28) {
      Spacer()

      Image("Cficon")
        .resizable()
        .aspectRatio(contentMode: .fit)
        .frame(width: 120, height: 120)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.1), radius: 10, x: 0, y: 5)

      Text("vkey")
        .font(VK.Font.sans(40, .bold))

      Text("Bộ gõ tiếng Việt cho macOS")
        .font(VK.Font.sans(20))
        .foregroundColor(VK.Color.fg2)

      VStack(spacing: 16) {
        FeatureRow(icon: "keyboard", text: "Gõ tiếng Việt dễ dàng với Telex hoặc VNI")
        FeatureRow(icon: "bolt.fill", text: "Nhanh, nhẹ, không làm chậm máy")
        FeatureRow(icon: "lock.shield", text: "An toàn, không gửi dữ liệu đi đâu")
      }
      .padding(.horizontal, 48)
      .padding(.top, 20)

      Spacer()

      Button {
        withAnimation { viewModel.currentStep = .permission }
      } label: {
        HStack {
          Text("Bắt đầu cài đặt")
          Image(systemName: "arrow.right")
        }
        .frame(width: 240)
      }
      .buttonStyle(.borderedProminent)
      .controlSize(.large)

      Spacer().frame(height: 24)
    }
  }
}

struct FeatureRow: View {
  let icon: String
  let text: String

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: icon)
        .frame(width: 32)
        .foregroundColor(VK.Color.brand)
      Text(text)
        .font(VK.Font.sans(13))
      Spacer()
    }
  }
}

// MARK: - Step 2: Permission

struct PermissionStepView: View {
  @ObservedObject var viewModel: OnboardingViewModel
  let appState: AppState
  @State private var hasRequestedPermission = false

  var body: some View {
    VStack(spacing: 12) {
      HStack {
        Text("Cấp quyền \(AccessibilityPermissionPane.names().vi)")
          .font(VK.Font.sans(28, .semibold))
        Spacer()
        Text("Bước 2/4")
          .font(VK.Font.sans(18))
          .foregroundColor(VK.Color.fg2)
      }
      .padding(.horizontal, 48)
      .padding(.top, 24)

      Image("PermissionGuide")
        .resizable()
        .aspectRatio(contentMode: .fit)
        .frame(maxHeight: 260)
        .cornerRadius(8)
        .shadow(color: .black.opacity(0.15), radius: 8, x: 0, y: 4)
        .padding(.horizontal, 20)

      VStack(alignment: .leading, spacing: 14) {
        NumberedStepRow(
          number: 1, text: "Bấm nút bên dưới để mở Cài đặt",
          isCompleted: hasRequestedPermission)
        NumberedStepRow(
          number: 2, text: "Bật công tắc bên cạnh \"vkey\"",
          isCompleted: viewModel.permissionGranted)
        NumberedStepRow(
          number: 3, text: "Xác thực bằng vân tay hoặc mật khẩu",
          isCompleted: viewModel.permissionGranted)
      }
      .padding(.horizontal, 48)

      Spacer()

      if viewModel.permissionGranted {
        HStack(spacing: 8) {
          Image(systemName: "checkmark.circle.fill")
            .foregroundColor(VK.Color.success)
          Text("Đã cấp quyền thành công!")
            .foregroundColor(VK.Color.success)
        }
        .font(VK.Font.sans(16, .medium))
      } else {
        VStack(spacing: 10) {
          Button {
            AccessibilityPermissionPane.openSettings()
            hasRequestedPermission = true
          } label: {
            HStack {
              Image(systemName: "gear")
              Text("Mở Cài đặt \(AccessibilityPermissionPane.names().vi)")
            }
            .frame(width: 280)
          }
          .buttonStyle(.borderedProminent)
          .controlSize(.large)

          if hasRequestedPermission {
            HStack(spacing: 8) {
              ProgressView()
                .scaleEffect(0.7)
              Text("Đang chờ cấp quyền...")
                .font(VK.Font.sans(14))
                .foregroundColor(VK.Color.fg2)
            }
          }
        }
      }

      Spacer().frame(height: 16)
    }
    .onAppear {
      viewModel.startPermissionPolling(eventHook: appState.eventHook)
    }
    .onDisappear {
      viewModel.stopPermissionPolling()
    }
  }
}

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

struct TypingMethodCard: View {
  let method: TypingMethods
  let isSelected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      VStack(alignment: .leading, spacing: 8) {
        HStack {
          Text(method.rawValue)
            .font(VK.Font.sans(18, .semibold))
          Spacer()
          if isSelected {
            Image(systemName: "checkmark.circle.fill")
              .foregroundColor(VK.Color.brand)
          }
        }

        Text(method == .Telex ? "aa->â, aw->ă, as->á" : "a6->â, a8->ă, a1->á")
          .font(VK.Font.sans(18))
          .foregroundColor(VK.Color.fg2)
      }
      .padding(12)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(isSelected ? VK.Color.brand.opacity(0.1) : VK.Color.subtleFill)
      .cornerRadius(8)
      .overlay(
        RoundedRectangle(cornerRadius: 8)
          .stroke(isSelected ? VK.Color.brand : Color.clear, lineWidth: 2)
      )
    }
    .buttonStyle(.plain)
  }
}

// MARK: - Step 4: Remove IME

struct RemoveIMEStepView: View {
  @ObservedObject var viewModel: OnboardingViewModel
  let appState: AppState
  @State private var currentPage = 0
  @State private var carouselTimer: Timer? = nil

  let carouselImages = [
    ("RemoveIME1", "Bước 1: Chọn bộ gõ cần gỡ"),
    ("RemoveIME2", "Bước 2: Bấm dấu trừ để gỡ"),
  ]

  var body: some View {
    VStack(spacing: 16) {
      HStack {
        Text("Gỡ bỏ bộ gõ cũ")
          .font(VK.Font.sans(28, .semibold))
        Spacer()
        Text("Bước 4/4")
          .font(VK.Font.sans(16))
          .foregroundColor(VK.Color.fg2)
      }
      .padding(.horizontal, 48)
      .padding(.top, 24)

      HStack(spacing: 12) {
        Image(systemName: "exclamationmark.triangle.fill")
          .font(VK.Font.icon(34, .regular))
          .foregroundColor(VK.Color.warning)

        VStack(alignment: .leading, spacing: 4) {
          Text("Tránh xung đột bộ gõ")
            .font(VK.Font.sans(22, .semibold))
          Text(
            "Nên gỡ Telex, SimpleTelex hoặc các bộ gõ tiếng Việt khác để tránh xung đột."
          )
          .font(VK.Font.sans(15))
          .foregroundColor(VK.Color.fg2)
        }
      }
      .padding(14)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(VK.Color.warning.opacity(0.1))
      .cornerRadius(10)
      .padding(.horizontal, 48)

      VStack(spacing: 8) {
        ZStack {
          ForEach(0..<carouselImages.count, id: \.self) { index in
            VStack(spacing: 8) {
              Image(carouselImages[index].0)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .cornerRadius(10)
                .shadow(color: .black.opacity(0.15), radius: 8, x: 0, y: 4)
                .padding(.horizontal, 48)

              Text(carouselImages[index].1)
                .font(VK.Font.sans(16))
                .foregroundColor(VK.Color.fg2)
            }
            .opacity(currentPage == index ? 1 : 0)
            .animation(.easeInOut(duration: 0.5), value: currentPage)
          }
        }
        .frame(height: 320)

        HStack(spacing: 8) {
          ForEach(0..<carouselImages.count, id: \.self) { index in
            Circle()
              .fill(currentPage == index ? VK.Color.brand : VK.Color.border2)
              .frame(width: 10, height: 10)
              .animation(.easeInOut(duration: 0.3), value: currentPage)
          }
        }
        .padding(.top, 4)
      }
      .onAppear(perform: startCarouselTimer)
      .onDisappear(perform: stopCarouselTimer)

      VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 8) {
          Image(systemName: "1.circle.fill").foregroundColor(VK.Color.brand)
          Text("Mở System Settings → Keyboard → Input Sources").font(VK.Font.sans(14))
        }
        HStack(spacing: 8) {
          Image(systemName: "2.circle.fill").foregroundColor(VK.Color.brand)
          Text("Chọn bộ gõ tiếng Việt (Telex, SimpleTelex...)").font(VK.Font.sans(14))
        }
        HStack(spacing: 8) {
          Image(systemName: "3.circle.fill").foregroundColor(VK.Color.brand)
          Text("Bấm dấu trừ (-) để gỡ bỏ").font(VK.Font.sans(14))
        }
      }
      .padding(.horizontal, 48)

      Spacer()

      Button {
        if let url = URL(
          string: "x-apple.systempreferences:com.apple.preference.keyboard?InputSources")
        {
          NSWorkspace.shared.open(url)
        }
      } label: {
        HStack {
          Image(systemName: "gear")
          Text("Mở Cài đặt Bàn phím")
        }
        .frame(width: 260)
      }
      .buttonStyle(.bordered)
      .controlSize(.regular)

      Button {
        stopCarouselTimer()
        viewModel.completeOnboarding(appState: appState)
      } label: {
        HStack {
          Text("Hoàn tất cài đặt")
          Image(systemName: "checkmark")
        }
        .frame(width: 260)
      }
      .buttonStyle(.borderedProminent)
      .controlSize(.large)

      Text("Ứng dụng sẽ khởi động lại sau khi hoàn tất.")
        .font(VK.Font.sans(12))
        .foregroundColor(VK.Color.fg2)

      Spacer().frame(height: 12)
    }
  }

  private func startCarouselTimer() {
    carouselTimer?.invalidate()
    carouselTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { _ in
      withAnimation {
        currentPage = (currentPage + 1) % carouselImages.count
      }
    }
  }

  private func stopCarouselTimer() {
    carouselTimer?.invalidate()
    carouselTimer = nil
  }
}
