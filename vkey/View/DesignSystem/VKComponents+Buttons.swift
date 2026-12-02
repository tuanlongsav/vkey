//
//  VKComponents+Buttons.swift
//  vkey — VKButton & VKButtonStyle.
//

import SwiftUI

// MARK: - Button

struct VKButton: View {
  enum Variant { case primary, secondary, ghost, danger }
  enum Size { case sm, md }
  var title: String
  var icon: String?
  var variant: Variant = .secondary
  var size: Size = .md
  var fullWidth: Bool = false
  var disabled: Bool = false
  var action: () -> Void

  private var fg: Color {
    switch variant {
    case .primary: return .white
    case .secondary, .ghost: return VK.Color.fg1
    case .danger:  return VK.Color.danger
    }
  }
  private var bg: Color {
    switch variant {
    case .primary: return VK.Color.brand
    case .secondary: return VK.Color.bgElevated
    case .ghost: return .clear
    case .danger: return VK.Color.dangerSoft
    }
  }
  private var border: Color {
    switch variant {
    case .primary, .ghost: return .clear
    case .secondary: return VK.Color.border1
    case .danger: return VK.Color.danger.opacity(0.3)
    }
  }

  var body: some View {
    Button(action: action) {
      HStack(spacing: 8) {
        if let icon {
          Image(systemName: icon).font(VK.Font.icon(size == .sm ? 12 : 14))
        }
        Text(title).font(VK.Font.sans(13.5, .medium))
      }
      .foregroundStyle(fg)
      .frame(maxWidth: fullWidth ? .infinity : nil)
      .frame(height: size == .sm ? 30 : 36)
      .padding(.horizontal, 14)
    }
    .buttonStyle(VKButtonStyle(variant: variant, baseBG: bg, border: border, disabled: disabled))
    .vkFocusRing(radius: VK.Radius.md, onBrand: variant == .primary)
    .disabled(disabled)
  }
}

struct VKButtonStyle: ButtonStyle {
  let variant: VKButton.Variant
  let baseBG: Color
  let border: Color
  let disabled: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var hovering = false

  func makeBody(configuration: Configuration) -> some View {
    let pressed = configuration.isPressed
    let shape = RoundedRectangle(cornerRadius: VK.Radius.md, style: .continuous)
    let fill: AnyShapeStyle = {
      switch variant {
      case .primary:
        if pressed { return AnyShapeStyle(VK.Color.brand700) }
        if hovering { return AnyShapeStyle(VK.Color.brand600) }
        return AnyShapeStyle(VK.Color.brandGradient)
      case .danger:
        if pressed { return AnyShapeStyle(VK.Color.danger.opacity(0.22)) }
        if hovering { return AnyShapeStyle(VK.Color.danger.opacity(0.14)) }
        return AnyShapeStyle(baseBG)
      case .secondary, .ghost:
        if pressed { return AnyShapeStyle(VK.Color.bgPress) }
        if hovering { return AnyShapeStyle(VK.Color.bgHover) }
        return AnyShapeStyle(baseBG)
      }
    }()
    return configuration.label
      .background(shape.fill(fill).overlay(shape.strokeBorder(border, lineWidth: 1)))
      .shadow(
        color: (variant == .primary && VK.isNeural)
          ? VK.Color.glow.opacity(0.5 * VK.glowK) : .clear,
        radius: 9, x: 0, y: 4)
      .scaleEffect(pressed && !reduceMotion ? 0.985 : 1)
      .opacity(disabled ? 0.45 : 1)
      .contentShape(shape)
      .onHover { hovering = $0 && !disabled }
      .animation(reduceMotion ? nil : VK.Motion.easeOut, value: pressed)
      .animation(reduceMotion ? nil : VK.Motion.easeOut, value: hovering)
  }
}
