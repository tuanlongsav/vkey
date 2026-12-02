//
//  VKComponents+Controls.swift
//  vkey — Controls: VKSwitchStyle, VKIconButton, VKSegmented.
//

import SwiftUI

// MARK: - Switch

/// Công tắc của vkey: bật = màu nhấn, tắt = rãnh trung tính, phân biệt rõ cả khi
/// cửa sổ không ở phía trước (công tắc hệ thống khi đó xám cả hai trạng thái).
/// Không vẽ nhãn; nhãn vẫn đọc được qua VoiceOver.
struct VKSwitchStyle: ToggleStyle {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    let on = configuration.isOn
    return Button {
      withAnimation(reduceMotion ? nil : VK.Motion.spring) { configuration.isOn.toggle() }
    } label: {
      ZStack(alignment: on ? .trailing : .leading) {
        Capsule(style: .continuous)
          .fill(on ? VK.Color.brand : VK.Color.switchOff)
        Circle()
          .fill(on ? Color.white : VK.Color.switchKnobOff)
          .frame(width: 18, height: 18)
          .shadow(color: .black.opacity(0.25), radius: 1, y: 0.5)
          .padding(2)
      }
      .frame(width: 38, height: 22)
      .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .opacity(isEnabled ? 1 : 0.45)
    .vkFocusRing(radius: 11)
    .accessibilityRepresentation {
      Toggle(isOn: configuration.$isOn) { configuration.label }
    }
  }
}

extension ToggleStyle where Self == VKSwitchStyle {
  static var vk: VKSwitchStyle { VKSwitchStyle() }
}

// MARK: - IconButton

/// Nút chỉ có biểu tượng. `label` bắt buộc: là tooltip và nhãn VoiceOver.
struct VKIconButton: View {
  var systemName: String
  var label: String
  var tint: Color = VK.Color.fg2
  var size: CGFloat = 28
  var action: () -> Void

  @State private var hovering = false

  var body: some View {
    Button(action: action) {
      Image(systemName: systemName)
        .font(VK.Font.icon(size * 0.5, .medium))
        .foregroundStyle(tint)
        .frame(width: size, height: size)
        .background(
          RoundedRectangle(cornerRadius: VK.Radius.sm, style: .continuous)
            .fill(hovering ? VK.Color.bgHover : .clear))
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hovering = $0 }
    .help(label)
    .accessibilityLabel(label)
    .vkFocusRing(radius: VK.Radius.sm)
  }
}

// MARK: - Segmented

struct VKSegmented<T: Hashable>: View {
  @Binding var selection: T
  var options: [(value: T, label: String)]
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var hovered: T?

  var body: some View {
    HStack(spacing: 2) {
      ForEach(options, id: \.value) { opt in
        let active = selection == opt.value
        let isHover = hovered == opt.value && !active
        Button {
          withAnimation(reduceMotion ? nil : VK.Motion.spring) { selection = opt.value }
        } label: {
          Text(opt.label)
            .font(VK.Font.sans(12.5, .medium))
            .foregroundStyle(active || isHover ? VK.Color.fg1 : VK.Color.fg2)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(
              RoundedRectangle(cornerRadius: VK.Radius.scaled(7), style: .continuous)
                .fill(active ? VK.Color.bgElevated : (isHover ? VK.Color.bgHover : .clear))
                .overlay(
                  RoundedRectangle(cornerRadius: VK.Radius.scaled(7), style: .continuous)
                    .strokeBorder(active ? VK.Color.border1 : .clear, lineWidth: 1)
                )
                .shadow(color: active ? .black.opacity(0.08) : .clear, radius: 1, y: 1)
            )
        }
        .buttonStyle(.plain)
        .vkFocusRing(radius: VK.Radius.scaled(7))
        .onHover { hovered = $0 ? opt.value : (hovered == opt.value ? nil : hovered) }
      }
    }
    .padding(2)
    .background(
      RoundedRectangle(cornerRadius: VK.Radius.md, style: .continuous)
        .fill(VK.Color.bgSunken)
        .overlay(
          RoundedRectangle(cornerRadius: VK.Radius.md, style: .continuous)
            .strokeBorder(VK.Color.border1, lineWidth: 1)
        )
    )
  }
}
