//
//  VKSettingsSceneRoot.swift
//  vkey — Gốc của scene `Settings`: chỉ dựng cây view thật khi cửa sổ đang hiện.
//
//  Vì sao: scene `Settings` của SwiftUI giữ NSHostingView (và toàn bộ cây view,
//  gồm hàng chục nghìn PropertyList.Element / SVGAttribute) sau khi cửa sổ đóng,
//  nên footprint không giảm. Khi cửa sổ đóng ta thay nội dung bằng khung rỗng
//  cùng kích thước tối thiểu; mở lại (didBecomeKey, hoặc hiện ra dù chưa key) thì dựng lại.
//  Tab đang chọn nằm ở `@AppStorage("vk-settings-tab")`, khung cửa sổ ở autosave
//  của NSWindow, theme ở `Defaults` — đều sống ngoài cây view nên không mất.
//

import AppKit
import SwiftUI

struct VKSettingsSceneRoot: View {
  @State private var isShown = true

  var body: some View {
    Group {
      if isShown {
        VKSettingsView()
      } else {
        // Khung rỗng giữ kích thước tối thiểu như VKSettingsView để cửa sổ không co lại.
        Color.clear.frame(minWidth: 820, minHeight: 600)
      }
    }
    .background(VKWindowVisibilityTracker { visible in
      if isShown != visible { isShown = visible }
    })
  }
}

/// NSView vô hình nằm ngoài nhánh bị huỷ: báo cửa sổ chứa nó đóng (willClose) / hiện lại (didBecomeKey / occlusion visible).
private struct VKWindowVisibilityTracker: NSViewRepresentable {
  var onChange: (Bool) -> Void

  func makeNSView(context: Context) -> TrackerView {
    let v = TrackerView()
    v.onChange = onChange
    return v
  }

  func updateNSView(_ nsView: TrackerView, context: Context) {
    nsView.onChange = onChange
  }

  final class TrackerView: NSView {
    var onChange: (Bool) -> Void = { _ in }
    private var observers: [NSObjectProtocol] = []

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      removeObservers()
      guard let w = window else { return }
      let center = NotificationCenter.default
      observers.append(
        center.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) {
          [weak self] _ in self?.onChange(false)
        })
      observers.append(
        center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: w, queue: .main) {
          [weak self] _ in self?.onChange(true)
        })
      // Cửa sổ hiện lại mà chưa thành key (app chỉ ở thanh menu, chưa active): vẫn dựng nội dung.
      observers.append(
        center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: w, queue: .main) {
          [weak self, weak w] _ in
          if let w, w.occlusionState.contains(.visible) { self?.onChange(true) }
        })
    }

    private func removeObservers() {
      observers.forEach { NotificationCenter.default.removeObserver($0) }
      observers = []
    }

    deinit { removeObservers() }
  }
}
