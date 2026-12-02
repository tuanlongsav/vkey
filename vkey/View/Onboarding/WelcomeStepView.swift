//
//  WelcomeStepView.swift
//  vkey
//
//  Onboarding bước 1: Chào mừng.
//

import Cocoa
import Defaults
import SwiftUI
import VKeyCore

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
