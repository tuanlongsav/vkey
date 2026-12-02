//
//  VKComponents.swift
//  vkey — Core UI primitives for Settings & Sheets.
//

import SwiftUI

// MARK: - Focus ring

extension View {
  func vkFocusRing(radius: CGFloat, onBrand: Bool = false) -> some View {
    modifier(VKFocusRingModifier(radius: radius, onBrand: onBrand))
  }
}

private struct VKFocusRingModifier: ViewModifier {
  var radius: CGFloat
  var onBrand: Bool
  @FocusState private var focused: Bool

  func body(content: Content) -> some View {
    content
      .focused($focused)
      .overlay(
        RoundedRectangle(cornerRadius: radius + 2, style: .continuous)
          .strokeBorder(
            onBrand ? Color.white.opacity(0.9) : VK.Color.brand.opacity(0.9),
            lineWidth: focused ? 2 : 0)
          .padding(-3)
          .allowsHitTesting(false)
      )
  }
}

// MARK: - Card Background

struct VKCardBackground: View {
  var radius: CGFloat = VK.Radius.lg

  var body: some View {
    RoundedRectangle(cornerRadius: radius, style: .continuous)
      .fill(VK.Color.bgElevated)
      .overlay(
        RoundedRectangle(cornerRadius: radius, style: .continuous)
          .strokeBorder(VK.Color.border1, lineWidth: 1)
      )
  }
}

// MARK: - Section

struct VKSection<Content: View>: View {
  var title: String?
  @ViewBuilder var content: Content

  init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
    self.title = title
    self.content = content()
  }

  var body: some View {
    VStack(alignment: .leading, spacing: VK.Space.s2) {
      if let title {
        // Viết thường kiểu câu: chữ hoa toàn bộ làm dấu tiếng Việt khó đọc.
        Text(title)
          .font(VK.Font.sans(13, .semibold))
          .foregroundStyle(VK.Color.fg2)
          .padding(.horizontal, 4)
          .accessibilityAddTraits(.isHeader)
      }
      content
    }
  }
}

// MARK: - GroupHint

struct VKGroupHint: View {
  var text: String
  init(_ text: String) { self.text = text }
  var body: some View {
    Text(text)
      .font(.vk(.small))
      .foregroundStyle(VK.Color.fgMuted)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 4)
      .padding(.top, 2)
  }
}

// MARK: - EmptyState

struct VKEmptyState: View {
  var systemImage: String
  var title: String
  var message: String?
  var actionTitle: String?
  var action: (() -> Void)?

  init(
    systemImage: String,
    title: String,
    message: String? = nil,
    actionTitle: String? = nil,
    action: (() -> Void)? = nil
  ) {
    self.systemImage = systemImage
    self.title = title
    self.message = message
    self.actionTitle = actionTitle
    self.action = action
  }

  var body: some View {
    VStack(spacing: VK.Space.s3) {
      Image(systemName: systemImage)
        .font(VK.Font.icon(30, .regular))
        .foregroundStyle(VK.Color.fgMuted.opacity(0.7))
      VStack(spacing: VK.Space.s1) {
        Text(title).font(.vk(.h4)).foregroundStyle(VK.Color.fg1)
        if let message {
          Text(message).font(.vk(.small)).foregroundStyle(VK.Color.fgMuted)
            .multilineTextAlignment(.center)
        }
      }
      if let actionTitle, let action {
        VKButton(title: actionTitle, variant: .secondary, size: .sm, action: action)
      }
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, VK.Space.s7)
    .padding(.horizontal, VK.Space.s4)
  }
}
