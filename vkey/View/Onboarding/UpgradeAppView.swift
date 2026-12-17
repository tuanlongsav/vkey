//
//  UpgradeAppView.swift
//  vkey
//
//  Hướng dẫn cấp lại quyền Trợ năng sau khi cập nhật phiên bản mới.
//

import Cocoa
import Combine
import SwiftUI

struct UpgradeAppView: View {
  @EnvironmentObject var appState: AppState

  @State private var hasRequestedPermission = false
  @State private var permissionGranted = false
  private let permissionTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

  var body: some View {
    VStack(spacing: 16) {
      HStack {
        Image("Cficon")
          .resizable()
          .aspectRatio(contentMode: .fit)
          .frame(width: 40, height: 40)
          .clipShape(RoundedRectangle(cornerRadius: 8))

        VStack(alignment: .leading, spacing: 2) {
          Text("Cập nhật vkey thành công!")
            .font(VK.Font.sans(18, .bold))
          Text("Cần cấp lại quyền \(AccessibilityPermissionPane.names().vi)")
            .font(VK.Font.sans(13))
            .foregroundColor(VK.Color.fg2)
        }
        Spacer()
      }
      .padding(.horizontal, 30)
      .padding(.top, 20)

      AccessibilityPermissionGuideSection(
        imageMaxHeight: 200,
        steps: [
          AccessibilityPermissionGuideStep(
            number: 1,
            text: "Bấm nút bên dưới để mở \(AccessibilityPermissionPane.displayName) trong Cài đặt Hệ thống",
            isCompleted: hasRequestedPermission),
          AccessibilityPermissionGuideStep(
            number: 2,
            text: "Chọn 'vkey' và ấn nút '-' ở dưới danh sách để xoá bỏ quyền cũ",
            isCompleted: permissionGranted),
          AccessibilityPermissionGuideStep(
            number: 3,
            text: "Ấn nút '+' rồi chọn 'vkey' trong Applications để cấp quyền mới",
            isCompleted: permissionGranted),
        ],
        stepSpacing: 12,
        stepHorizontalPadding: 30,
        stepStyle: .compact,
        permissionGranted: permissionGranted,
        hasRequestedPermission: hasRequestedPermission,
        openButtonWidth: 240,
        waitingFontSize: 13,
        onOpenSettings: {
          AccessibilityPermissionPane.openSettings()
          hasRequestedPermission = true
        }
      ) {
        VStack(spacing: 12) {
          AccessibilityPermissionSuccessBadge()

          Button(action: relaunchApp) {
            HStack {
              Text("Khởi động lại")
              Image(systemName: "arrow.clockwise")
            }
            .frame(width: 200)
          }
          .buttonStyle(.borderedProminent)
          .controlSize(.large)
        }
      }

      Spacer().frame(height: 16)
    }
    .frame(width: 520, height: 480)
    .onReceive(permissionTimer) { _ in
      if hasRequestedPermission && !permissionGranted {
        permissionGranted = appState.eventHook.isTrusted(prompt: false)
      }
    }
  }

  private func relaunchApp() {
    let url = Bundle.main.bundleURL
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.createsNewApplicationInstance = true

    NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, _ in
      DispatchQueue.main.async {
        NSApp.terminate(nil)
      }
    }
  }
}
