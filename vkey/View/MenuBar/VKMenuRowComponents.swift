//
//  VKMenuRowComponents.swift
//  vkey
//
//  Các thành phần con của Menu Bar panel: hàng menu, header trạng thái VI/EN,
//  separator, công tắc nhỏ, hàng chọn kiểu gõ, shortcut badge và nút icon footer.
//  Panel luôn nền tối nên màu chữ/viền dùng trắng trong suốt có chủ ý.
//

import SwiftUI
import VKeyCore

struct VKMenuPressStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? 0.98 : 1)
      .opacity(configuration.isPressed ? 0.85 : 1)
      .animation(.easeOut(duration: 0.10), value: configuration.isPressed)
  }
}

struct VKMenuRow<Trailing: View>: View {
  let icon: String
  let title: String
  var iconTint: Color? = nil
  /// Khác nil khi hàng là công tắc: VoiceOver đọc "Bật/Tắt" thay vì chỉ tiêu đề.
  var toggleState: Bool? = nil
  var action: () -> Void
  @ViewBuilder var trailing: () -> Trailing

  @State private var hover = false

  init(
    _ icon: String,
    _ title: String,
    iconTint: Color? = nil,
    toggleState: Bool? = nil,
    action: @escaping () -> Void,
    @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }
  ) {
    self.icon = icon
    self.title = title
    self.iconTint = iconTint
    self.toggleState = toggleState
    self.action = action
    self.trailing = trailing
  }

  var body: some View {
    Button(action: action) {
      HStack(spacing: 10) {
        Image(systemName: icon)
          .font(VK.Font.icon(13, .medium))
          .symbolRenderingMode(.hierarchical)
          .frame(width: 18, height: 18)
          .foregroundStyle(hover ? Color.white : (iconTint ?? Color.white.opacity(0.85)))
        Text(title)
          .font(VK.Font.sans(13.5))
          .foregroundStyle(Color.white.opacity(hover ? 1 : 0.95))
        Spacer(minLength: 8)
        trailing()
      }
      .padding(.horizontal, 10)
      .frame(height: 32)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(
        RoundedRectangle(cornerRadius: VK.Radius.scaled(7), style: .continuous)
          .fill(hover ? AnyShapeStyle(VK.Color.brandGradient) : AnyShapeStyle(Color.clear))
      )
      .contentShape(RoundedRectangle(cornerRadius: VK.Radius.scaled(7), style: .continuous))
    }
    .buttonStyle(VKMenuPressStyle())
    .onHover { h in
      withAnimation(.easeOut(duration: 0.12)) { hover = h }
    }
    .accessibilityValue(toggleState.map { $0 ? "Bật" : "Tắt" } ?? "")
    .accessibilityAddTraits(toggleState == nil ? [] : [.isToggle])
  }
}

struct VKMenuSep: View {
  var body: some View {
    Rectangle()
      .fill(Color.white.opacity(0.08))
      .frame(height: 1)
      .padding(.horizontal, 10)
      .padding(.vertical, 5)
  }
}

/// Công tắc nhỏ chỉ để hiển thị trạng thái; bấm vào cả hàng (`VKMenuRow`) để đổi.
struct VKMenuSwitch: View {
  var on: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    ZStack(alignment: on ? .trailing : .leading) {
      Capsule(style: .continuous)
        .fill(on ? VK.Color.brand : VK.Color.switchOff)
      Circle()
        .fill(on ? Color.white : VK.Color.switchKnobOff)
        .frame(width: 14, height: 14)
        .padding(2)
    }
    .frame(width: 32, height: 18)
    .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.7), value: on)
    .accessibilityHidden(true)
  }
}

/// Hàng "Kiểu gõ" với nút chọn Telex / VNI ngay trên hàng.
struct VKMenuMethodRow: View {
  @Binding var selection: TypingMethods

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: "keyboard")
        .font(VK.Font.icon(13, .medium))
        .symbolRenderingMode(.hierarchical)
        .frame(width: 18, height: 18)
        .foregroundStyle(Color.white.opacity(0.85))
      Text("Kiểu gõ")
        .font(VK.Font.sans(13.5))
        .foregroundStyle(Color.white.opacity(0.95))
      Spacer(minLength: 8)
      HStack(spacing: 2) {
        ForEach(TypingMethods.allCases, id: \.self) { method in
          let active = selection == method
          Button {
            selection = method
          } label: {
            Text(method.rawValue)
              .font(VK.Font.sans(12, .semibold))
              .foregroundStyle(active ? Color.white : Color.white.opacity(0.7))
              .padding(.horizontal, 10)
              .padding(.vertical, 4)
              .background(
                RoundedRectangle(cornerRadius: VK.Radius.scaled(6), style: .continuous)
                  .fill(active ? AnyShapeStyle(VK.Color.brandGradient) : AnyShapeStyle(Color.clear)))
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityLabel("Kiểu gõ \(method.rawValue)")
          .accessibilityAddTraits(active ? [.isSelected] : [])
        }
      }
      .padding(2)
      .background(
        RoundedRectangle(cornerRadius: VK.Radius.scaled(8), style: .continuous)
          .fill(Color.black.opacity(0.35))
          .overlay(
            RoundedRectangle(cornerRadius: VK.Radius.scaled(8), style: .continuous)
              .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)))
    }
    .padding(.horizontal, 10)
    .frame(height: 36)
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

struct VKShortcutBadge: View {
  let label: String
  init(_ label: String) { self.label = label }

  var body: some View {
    Text(label)
      .font(.vk(.monoSm))
      .foregroundStyle(Color.white.opacity(0.7))
      .padding(.horizontal, 5)
      .padding(.vertical, 2)
      .background(
        RoundedRectangle(cornerRadius: 4, style: .continuous)
          .fill(Color.white.opacity(0.07))
      )
      .overlay(
        RoundedRectangle(cornerRadius: 4, style: .continuous)
          .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5)
      )
  }
}

struct VKStatusHeaderRow: View {
  let isVietnamese: Bool
  let subtitle: String
  let action: () -> Void
  @State private var hover = false

  var body: some View {
    Button(action: action) {
      HStack(spacing: 10) {
        Image(isVietnamese ? "vn-flag" : "us-flag")
          .resizable().interpolation(.high)
          .frame(width: 26, height: 18)
          .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
          .overlay(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
              .strokeBorder(Color.white.opacity(0.25), lineWidth: 0.5))
          .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
          .accessibilityHidden(true)

        VStack(alignment: .leading, spacing: 1) {
          Text(isVietnamese ? "Tiếng Việt" : "English")
            .font(VK.Font.sans(14, .semibold))
            .foregroundStyle(.white)
          Text(subtitle)
            .font(VK.Font.sans(11.5))
            .foregroundStyle(Color.white.opacity(0.6))
        }

        Spacer(minLength: 8)

        HStack(spacing: 0) {
          segment("VI", active: isVietnamese)
          segment("EN", active: !isVietnamese)
        }
        .background(Capsule().fill(Color.white.opacity(0.07)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5))
        .accessibilityHidden(true)
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 8)
      .background(
        RoundedRectangle(cornerRadius: VK.Radius.scaled(8), style: .continuous)
          .fill(Color.white.opacity(hover ? 0.08 : 0.04))
      )
      .contentShape(RoundedRectangle(cornerRadius: VK.Radius.scaled(8), style: .continuous))
    }
    .buttonStyle(VKMenuPressStyle())
    .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hover = h } }
    .accessibilityLabel(isVietnamese ? "Đang gõ tiếng Việt" : "Đang gõ tiếng Anh")
    .accessibilityValue(subtitle)
    .accessibilityHint("Bấm để chuyển")
  }

  private func segment(_ label: String, active: Bool) -> some View {
    Text(label)
      .font(VK.Font.sans(11, .bold))
      .foregroundStyle(active ? Color.white : Color.white.opacity(0.55))
      .padding(.horizontal, 8)
      .padding(.vertical, 3.5)
      .background(
        Capsule().fill(active ? AnyShapeStyle(VK.Color.brandGradient) : AnyShapeStyle(Color.clear))
      )
      .animation(.spring(response: 0.3, dampingFraction: 0.75), value: active)
  }
}

struct VKFooterIconButton: View {
  let icon: String
  let help: String
  let action: () -> Void
  @State private var hover = false

  var body: some View {
    Button(action: action) {
      Image(systemName: icon)
        .font(VK.Font.icon(14, .medium))
        .symbolRenderingMode(.hierarchical)
        .foregroundStyle(Color.white.opacity(hover ? 1 : 0.7))
        .frame(width: 30, height: 28)
        .background(
          RoundedRectangle(cornerRadius: VK.Radius.scaled(6), style: .continuous)
            .fill(Color.white.opacity(hover ? 0.10 : 0))
        )
        .contentShape(RoundedRectangle(cornerRadius: VK.Radius.scaled(6), style: .continuous))
    }
    .buttonStyle(VKMenuPressStyle())
    .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hover = h } }
    .help(help)
    .accessibilityLabel(help)
  }
}
