//
//  Alerts.swift
//  vkey
//
//  Dựng `NSAlert` một chỗ. Bên gọi vẫn tự chỉnh cửa sổ (level, chính sách kích hoạt)
//  và tự `runModal()` khi cần đọc nút được bấm.
//

import AppKit

enum Alerts {
  /// `NSAlert` với tiêu đề, nội dung, kiểu (mặc định `.warning` — cũng là mặc định
  /// của `NSAlert`) và các nút theo thứ tự (nút đầu là `.alertFirstButtonReturn`).
  static func make(
    title: String,
    message: String,
    style: NSAlert.Style = .warning,
    buttons: [String] = []
  ) -> NSAlert {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = message
    alert.alertStyle = style
    for button in buttons { alert.addButton(withTitle: button) }
    return alert
  }

  /// Hiện alert chỉ có nút OK và chờ đóng.
  @MainActor
  static func show(title: String, message: String, style: NSAlert.Style = .warning) {
    make(title: title, message: message, style: style).runModal()
  }
}
