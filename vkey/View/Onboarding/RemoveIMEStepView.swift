//
//  RemoveIMEStepView.swift
//  vkey
//
//  Onboarding bước 4: Gỡ bộ gõ cũ.
//

import Cocoa
import Defaults
import SwiftUI
import VKeyCore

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
