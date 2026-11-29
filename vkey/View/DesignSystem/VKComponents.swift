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

// MARK: - RowGroup

struct VKRowGroup<Content: View>: View {
  @ViewBuilder var content: Content
  @Environment(\.colorScheme) private var scheme

  init(@ViewBuilder content: () -> Content) { self.content = content() }

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: VK.Radius.lg, style: .continuous)
    VStack(spacing: 0) {
      _VariadicDivided { content }
    }
    .background {
      if VK.Glass.isOn {
        shape.fill(VK.Glass.card(dark: scheme == .dark))
          .background(.ultraThinMaterial, in: shape)
      } else if VK.isNeural {
        shape.fill(scheme == .dark ? Color.white.opacity(0.045) : Color.white.opacity(0.86))
      } else {
        shape.fill(VK.Color.bgElevated)
      }
    }
    .clipShape(shape)
    .overlay(
      shape.strokeBorder(VK.Glass.isOn ? VK.Glass.edgeLo : VK.Color.border1, lineWidth: 1)
    )
  }
}

private struct _VariadicDivided<Content: View>: View {
  @ViewBuilder var content: Content
  var body: some View {
    _VariadicView.Tree(_DividedLayout()) { content }
  }
}

private struct _DividedLayout: _VariadicView.MultiViewRoot {
  @ViewBuilder
  func body(children: _VariadicView.Children) -> some View {
    let last = children.last?.id
    ForEach(children) { child in
      child
      if child.id != last {
        Rectangle()
          .fill(VK.Color.border1)
          .frame(height: 1)
      }
    }
  }
}

// MARK: - IconTile

struct VKIconTile: View {
  var systemName: String
  var color: Color = VK.Color.brand
  var size: CGFloat = 28

  var body: some View {
    let accent = VK.Color.tileAccent(color)
    if VK.Glass.isOn || VK.isNeural {
      let shape = RoundedRectangle(cornerRadius: VK.Radius.scaled(11), style: .continuous)
      shape.fill(accent.opacity(0.20))
        .frame(width: size, height: size)
        .background(.ultraThinMaterial, in: shape)
        .overlay(
          Image(systemName: systemName)
            .font(VK.Font.icon(size * 0.48))
            .foregroundStyle(accent))
        .overlay(shape.strokeBorder(accent.opacity(0.32), lineWidth: 1))
        .overlay(
          shape.strokeBorder(Color.white.opacity(0.45), lineWidth: 0.5)
            .blendMode(.screen))
        .shadow(color: .black.opacity(0.18), radius: 3, x: 0, y: 2)
    } else {
      RoundedRectangle(cornerRadius: VK.Radius.scaled(8), style: .continuous)
        .fill(accent)
        .frame(width: size, height: size)
        .overlay(
          Image(systemName: systemName)
            .font(VK.Font.icon(size * 0.5))
            .foregroundStyle(.white))
        .overlay(
          RoundedRectangle(cornerRadius: VK.Radius.scaled(8), style: .continuous)
            .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.12), radius: 1.5, x: 0, y: 1)
    }
  }
}

// MARK: - Row & ToggleRow

struct VKRow<Control: View>: View {
  var icon: String?
  var iconColor: Color
  var label: String
  var hint: String?
  @ViewBuilder var control: Control

  init(
    icon: String? = nil,
    iconColor: Color = VK.Color.brand,
    label: String,
    hint: String? = nil,
    @ViewBuilder control: () -> Control
  ) {
    self.icon = icon
    self.iconColor = iconColor
    self.label = label
    self.hint = hint
    self.control = control()
  }

  var body: some View {
    HStack(spacing: VK.Space.s3) {
      if let icon {
        VKIconTile(systemName: icon, color: iconColor)
      }
      VStack(alignment: .leading, spacing: 2) {
        Text(label)
          .font(VK.Font.sans(13.5, .medium))
          .foregroundStyle(VK.Color.fg1)
          .fixedSize(horizontal: false, vertical: true)
        if let hint {
          Text(hint)
            .font(.vk(.small))
            .foregroundStyle(VK.Color.fgMuted)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      Spacer(minLength: VK.Space.s3)
      control
    }
    .padding(.horizontal, VK.Space.s4)
    .padding(.vertical, VK.Density.rowV)
  }
}

struct VKToggleRow: View {
  var icon: String?
  var iconColor: Color = VK.Color.brand
  var label: String
  var hint: String?
  @Binding var isOn: Bool

  var body: some View {
    VKRow(icon: icon, iconColor: iconColor, label: label, hint: hint) {
      Toggle(label, isOn: $isOn)
        .toggleStyle(.vk)
    }
  }
}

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
