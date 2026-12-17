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

      AccessibilityPermissionGuideSection(
        imageMaxHeight: 260,
        steps: [
          AccessibilityPermissionGuideStep(
            number: 1, text: "Bấm nút bên dưới để mở Cài đặt",
            isCompleted: hasRequestedPermission),
          AccessibilityPermissionGuideStep(
            number: 2, text: "Bật công tắc bên cạnh \"vkey\"",
            isCompleted: viewModel.permissionGranted),
          AccessibilityPermissionGuideStep(
            number: 3, text: "Xác thực bằng vân tay hoặc mật khẩu",
            isCompleted: viewModel.permissionGranted),
        ],
        stepSpacing: 14,
        stepHorizontalPadding: 48,
        stepStyle: .regular,
        permissionGranted: viewModel.permissionGranted,
        hasRequestedPermission: hasRequestedPermission,
        openButtonWidth: 280,
        waitingFontSize: 14,
        onOpenSettings: {
          AccessibilityPermissionPane.openSettings()
          hasRequestedPermission = true
        }
      ) {
        AccessibilityPermissionSuccessBadge()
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
