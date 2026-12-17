//
//  AccessibilityPermissionGuideSection.swift
//  vkey
//
//  Khối giao diện hướng dẫn cấp quyền Trợ năng dùng chung giữa
//  `PermissionStepView` (Onboarding) và `UpgradeAppView` (sau cập nhật).
//

import SwiftUI

struct AccessibilityPermissionGuideStep {
  let number: Int
  let text: String
  let isCompleted: Bool
}

struct AccessibilityPermissionGuideSection<GrantedExtra: View>: View {
  let imageMaxHeight: CGFloat
  let steps: [AccessibilityPermissionGuideStep]
  let stepSpacing: CGFloat
  let stepHorizontalPadding: CGFloat
  let stepStyle: NumberedStepRow.Style
  let permissionGranted: Bool
  let hasRequestedPermission: Bool
  let openButtonWidth: CGFloat
  let waitingFontSize: CGFloat
  let onOpenSettings: () -> Void
  @ViewBuilder let grantedExtra: () -> GrantedExtra

  init(
    imageMaxHeight: CGFloat,
    steps: [AccessibilityPermissionGuideStep],
    stepSpacing: CGFloat,
    stepHorizontalPadding: CGFloat,
    stepStyle: NumberedStepRow.Style,
    permissionGranted: Bool,
    hasRequestedPermission: Bool,
    openButtonWidth: CGFloat,
    waitingFontSize: CGFloat,
    onOpenSettings: @escaping () -> Void,
    @ViewBuilder grantedExtra: @escaping () -> GrantedExtra
  ) {
    self.imageMaxHeight = imageMaxHeight
    self.steps = steps
    self.stepSpacing = stepSpacing
    self.stepHorizontalPadding = stepHorizontalPadding
    self.stepStyle = stepStyle
    self.permissionGranted = permissionGranted
    self.hasRequestedPermission = hasRequestedPermission
    self.openButtonWidth = openButtonWidth
    self.waitingFontSize = waitingFontSize
    self.onOpenSettings = onOpenSettings
    self.grantedExtra = grantedExtra
  }

  var body: some View {
    Group {
      Image("PermissionGuide")
        .resizable()
        .aspectRatio(contentMode: .fit)
        .frame(maxHeight: imageMaxHeight)
        .cornerRadius(8)
        .shadow(color: .black.opacity(0.15), radius: 8, x: 0, y: 4)
        .padding(.horizontal, 20)

      VStack(alignment: .leading, spacing: stepSpacing) {
        ForEach(steps, id: \.number) { step in
          NumberedStepRow(
            number: step.number,
            text: step.text,
            isCompleted: step.isCompleted,
            style: stepStyle
          )
        }
      }
      .padding(.horizontal, stepHorizontalPadding)

      Spacer()

      if permissionGranted {
        grantedExtra()
      } else {
        VStack(spacing: 10) {
          Button(action: onOpenSettings) {
            HStack {
              Image(systemName: "gear")
              Text("Mở Cài đặt \(AccessibilityPermissionPane.names().vi)")
            }
            .frame(width: openButtonWidth)
          }
          .buttonStyle(.borderedProminent)
          .controlSize(.large)

          if hasRequestedPermission {
            HStack(spacing: 8) {
              ProgressView()
                .scaleEffect(0.7)
              Text("Đang chờ cấp quyền...")
                .font(VK.Font.sans(waitingFontSize))
                .foregroundColor(VK.Color.fg2)
            }
          }
        }
      }
    }
  }
}

struct AccessibilityPermissionSuccessBadge: View {
  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: "checkmark.circle.fill")
        .foregroundColor(VK.Color.success)
      Text("Đã cấp quyền thành công!")
        .foregroundColor(VK.Color.success)
    }
    .font(VK.Font.sans(16, .medium))
  }
}
