//
//  VKAppIdentityRow.swift
//  vkey
//
//  Dòng hiển thị icon + tên + bundle ID dùng chung giữa Smart Switch tab & các sheet chọn app.
//  (`RunningAppInfo` và `RunningAppsLookup` nằm trong `Platform/RunningAppsLookup.swift`.)
//

import AppKit
import SwiftUI

/// Hàng hiển thị icon app (24×24) + tên + bundle ID (monospace) dùng trong các sheet.
struct VKAppIdentityRow: View {
  let displayName: String
  let bundleId: String
  let icon: NSImage?

  init(displayName: String, bundleId: String, icon: NSImage? = nil) {
    self.displayName = displayName
    self.bundleId = bundleId
    self.icon = icon
  }

  var body: some View {
    HStack(spacing: 10) {
      if let icon {
        Image(nsImage: icon)
          .resizable()
          .frame(width: 24, height: 24)
      } else {
        Image(systemName: "app.dashed")
          .font(VK.Font.icon(22, .regular))
          .foregroundStyle(.tertiary)
          .frame(width: 24, height: 24)
      }
      VStack(alignment: .leading, spacing: 2) {
        Text(displayName)
          .font(.body)
          .lineLimit(1)
          .truncationMode(.middle)
        Text(bundleId)
          .font(.system(.caption2, design: .monospaced))
          .foregroundStyle(.secondary)
          .lineLimit(1)
          .truncationMode(.middle)
      }
    }
  }
}
