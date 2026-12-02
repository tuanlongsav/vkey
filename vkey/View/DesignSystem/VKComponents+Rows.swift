//
//  VKComponents+Rows.swift
//  vkey — Row containers: VKRowGroup, VKIconTile, VKRow, VKToggleRow.
//

import SwiftUI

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
