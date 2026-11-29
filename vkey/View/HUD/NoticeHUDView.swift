//
//  NoticeHUDView.swift
//  vkey
//
//  SwiftUI View & high-contrast palette cho Notice HUD (cảnh báo / cập nhật hoàn tất).
//

import SwiftUI

struct NoticeHUDView: View {
  let title: String
  let message: String
  let style: NoticeHUDWindow.Style
  let backgroundStrength: Double
  let uiTheme: UITheme

  /// HUD-only: nội dung luôn SF Rounded, không theo "Phông chữ" của theme (không có token tương ứng).
  private static let bodyFont = SwiftUI.Font.system(size: 13.5, weight: .semibold, design: .rounded)

  private var palette: VK.HUD.NoticePalette {
    switch style {
    case .warning: return VK.HUD.warning
    case .success: return VK.HUD.success
    }
  }
  private var iconName: String {
    switch style {
    case .warning: return "exclamationmark.triangle.fill"
    case .success: return "checkmark.circle.fill"
    }
  }
  /// Neural: success dùng đúng scrim của palette; warning đậm hơn một nấc (#120A06, riêng HUD này).
  private var neuralScrim: Color {
    style == .success ? VK.HUD.success.scrim : Color(.sRGB, red: 18 / 255, green: 10 / 255, blue: 6 / 255)
  }
  private var scrimStrength: Double { 0.55 + 0.45 * backgroundStrength }

  var body: some View {
    Group {
      switch uiTheme {
      case .glass:  glassBody
      case .neural: neuralBody
      case .tonal:  tonalBody
      }
    }
    .padding(HUDMetrics.shadowMargin)
  }

  private var warningContent: some View {
    HStack(alignment: .top, spacing: 14) {
      ZStack {
        Circle()
          .fill(palette.iconHalo.opacity(0.35))
          .frame(width: 40, height: 40)
        Circle()
          .strokeBorder(palette.accent.opacity(0.55), lineWidth: 1.5)
          .frame(width: 40, height: 40)
        Image(systemName: iconName)
          .font(VK.Font.icon(22, .bold))
          .foregroundStyle(
            LinearGradient(
              colors: [palette.accent, palette.accentDeep],
              startPoint: .top,
              endPoint: .bottom
            )
          )
          .shadow(color: palette.accent.opacity(0.6), radius: 4, y: 1)
      }
      .padding(.top, 1)

      VStack(alignment: .leading, spacing: 5) {
        Text(title)
          .font(VK.Font.hudDisplay(15, weight: .bold))
          .foregroundStyle(palette.titleText)
          .tracking(0.2)
        Text(message)
          .font(Self.bodyFont)
          .foregroundStyle(palette.bodyText)
          .multilineTextAlignment(.leading)
          .lineSpacing(2)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .padding(.vertical, 16)
    .padding(.horizontal, 18)
    .frame(maxWidth: 380)
  }

  private var tonalBody: some View {
    warningContent
      .background {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .fill(palette.scrim.opacity(0.94).opacity(scrimStrength))
      }
      .overlay {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .strokeBorder(palette.accent, lineWidth: 2)
      }
      .compositingGroup()
      .shadow(color: palette.accent.opacity(0.35), radius: 18, y: 0)
      .shadow(color: .black.opacity(0.42), radius: 20, y: 10)
  }

  private var glassBody: some View {
    warningContent
      .background {
        ZStack {
          HUDBackdrop(cornerRadius: 16)
          RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(palette.scrimGlass.opacity(0.90).opacity(scrimStrength))
        }
      }
      .overlay {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .strokeBorder(palette.accent, lineWidth: 2.5)
      }
      .overlay {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5) // HUD tối: viền kính trắng
          .padding(1)
      }
      .compositingGroup()
      .shadow(color: palette.accent.opacity(0.50), radius: 22, y: 0)
      .shadow(color: .black.opacity(0.48), radius: 22, y: 12)
  }

  private var neuralBody: some View {
    warningContent
      .background {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .fill(
            neuralScrim.opacity(0.55 + 0.37 * backgroundStrength))
      }
      .background { HUDBackdrop(cornerRadius: 16) }
      .overlay {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .strokeBorder(
            LinearGradient(
              colors: [palette.accent, palette.accentDeep],
              startPoint: .topLeading,
              endPoint: .bottomTrailing
            ),
            lineWidth: 2
          )
      }
      .compositingGroup()
      .shadow(color: palette.accent.opacity(0.55 * VK.glowK), radius: 24, y: 0)
      .shadow(color: .black.opacity(0.55), radius: 24, y: 14)
  }
}
