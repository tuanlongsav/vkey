//
//  PermissionStepView.swift
//  vkey
//
//  Onboarding bước 2: Cấp quyền.
//

import Cocoa
import Defaults
import SwiftUI
import VKeyCore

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
