//
//  MarketingSnapshotExporter.swift
//  vkey
//
//  Xuất PNG marketing từ SwiftUI thật — không cần quyền Ghi màn hình.
//  Chạy: vkey --export-marketing=/path/to/images
//

#if DEBUG
import AppKit
import Defaults
import SwiftUI
import VKeyCore

enum MarketingSnapshotExporter {

  static var isRequested: Bool {
    ProcessInfo.processInfo.arguments.contains { $0.hasPrefix("--export-marketing") }
  }

  private static var outputDirectory: URL {
    if let arg = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("--export-marketing=") }) {
      return URL(fileURLWithPath: String(arg.dropFirst("--export-marketing=".count)), isDirectory: true)
    }
    let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
    return cwd.appendingPathComponent("images", isDirectory: true)
  }

  @MainActor
  static func run(appDelegate: AppDelegate) {
    let out = outputDirectory
    try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

    // Lưu trạng thái theme/appearance hiện tại để khôi phục sau khi chụp.
    let savedTheme = Defaults[.uiTheme]
    let savedAppearanceMode = Defaults[.appearanceMode]
    let savedAppAppearance = NSApp.appearance
    let restoreUserPreferences = {
      Defaults[.uiTheme] = savedTheme
      Defaults[.appearanceMode] = savedAppearanceMode
      NSApp.appearance = savedAppAppearance
    }

    Defaults[.uiTheme] = .tonal
    Defaults[.appearanceMode] = .dark
    NSApp.appearance = NSAppearance(named: .darkAqua)

    appDelegate.isTrusted = true
    appDelegate.appState.typingMethod = .Telex
    appDelegate.appState.enabled = true

    let scale: CGFloat = 2.0
    let settingsSize = CGSize(width: 860, height: 640)

    exportMenuPanel(appDelegate: appDelegate, scale: scale, to: out)
    exportSettingsTabs(appDelegate: appDelegate, size: settingsSize, scale: scale, to: out)
    exportToggleHUD(scale: scale, to: out)
    exportNoticeHUD(to: out)

    // Ảnh chế độ sáng cho tab Chung; trả về tối ngay sau đó (carousel và bước khôi phục dùng chế độ tối).
    Defaults[.appearanceMode] = .light
    NSApp.appearance = NSAppearance(named: .aqua)
    snapshotHosting(
      VKSettingsView(initialTab: .general)
        .environmentObject(appDelegate.appState)
        .frame(width: settingsSize.width, height: settingsSize.height),
      size: settingsSize, scale: scale,
      file: out.appendingPathComponent("general-settings-light.png"))
    Defaults[.appearanceMode] = .dark
    NSApp.appearance = NSAppearance(named: .darkAqua)

    if ProcessInfo.processInfo.arguments.contains("--export-marketing-carousel") {
      runCarousel(
        appDelegate: appDelegate,
        on: secondaryDisplay(),
        onFinish: {
          restoreUserPreferences()
          NSApp.terminate(nil)
        })
    } else {
      restoreUserPreferences()
      NSApp.terminate(nil)
    }
  }

  // MARK: - Exports

  @MainActor
  private static func exportMenuPanel(appDelegate: AppDelegate, scale: CGFloat, to out: URL) {
    let view = VKMenuPanel(appDelegate: appDelegate)
      .frame(width: 292)
      .padding(16)
      .background(Color(white: 0.96))
    snapshotHosting(
      view, size: CGSize(width: 292, height: 520), scale: scale,
      file: out.appendingPathComponent("menubar-menu.png"))
  }

  @MainActor
  private static func exportSettingsTabs(
    appDelegate: AppDelegate,
    size: CGSize,
    scale: CGFloat,
    to out: URL
  ) {
    let tabs: [(VKTab, String)] = [
      (.general, "general-settings.png"),
      (.smart, "smart-switch-settings.png"),
      (.macro, "macro-settings.png"),
      (.spell, "spellcheck-settings.png"),
      (.stats, "statistics-settings.png"),
      (.theme, "theme-settings.png"),
    ]
    for (tab, filename) in tabs {
      let view = VKSettingsView(initialTab: tab)
        .environmentObject(appDelegate.appState)
        .frame(width: size.width, height: size.height)
      snapshotHosting(view, size: size, scale: scale, file: out.appendingPathComponent(filename))
    }
  }

  @MainActor
  private static func exportToggleHUD(scale: CGFloat, to out: URL) {
    for (enabled, name) in [(true, "hud-toggle-vi.png"), (false, "hud-toggle-en.png")] {
      ToggleHUDWindow.shared.show(isEnabled: enabled, duration: 60)
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.35))
      if let img = snapshotFrontPanel() {
        savePNG(img, to: out.appendingPathComponent(name))
      }
      ToggleHUDWindow.shared.hideImmediately()
    }
    if let vi = NSImage(contentsOf: out.appendingPathComponent("hud-toggle-vi.png")) {
      savePNG(vi, to: out.appendingPathComponent("hud-toggle.png"))
    }
  }

  @MainActor
  private static func exportNoticeHUD(to out: URL) {
    // Cùng định dạng với `appState.onUnknownSyllableNotice` ở AppDelegate.
    let word = "thoàng"
    let suggestions = ["thoáng", "thoảng"]
    let message = "Không phải âm tiết tiếng Việt. Gợi ý: \(suggestions.joined(separator: ", "))"
    NoticeHUDWindow.shared.show(message: message, title: "Từ lạ: \(word)", style: .warning, duration: 60)
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.35))
    if let img = snapshotFrontPanel() {
      savePNG(img, to: out.appendingPathComponent("hud-notice.png"))
    }
    NoticeHUDWindow.shared.hide()
  }

  // MARK: - Carousel

  @MainActor
  private static func runCarousel(
    appDelegate: AppDelegate,
    on display: NSScreen?,
    onFinish: @escaping @MainActor () -> Void
  ) {
    let screen = display ?? NSScreen.main!
    let frame = screen.visibleFrame

    let window = NSWindow(
      contentRect: frame,
      styleMask: [.borderless],
      backing: .buffered,
      defer: false,
      screen: screen
    )
    window.backgroundColor = NSColor(white: 0.97, alpha: 1)
    window.level = .floating
    window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    window.isOpaque = true

    let tabs = VKTab.allCases
    let host = NSHostingController(
      rootView: carouselPage(appDelegate: appDelegate, tab: tabs[0])
        .frame(width: 860, height: 640)
    )
    window.contentViewController = host
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)

    Task { @MainActor in
      for tab in tabs.dropFirst() {
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        host.rootView = carouselPage(appDelegate: appDelegate, tab: tab)
          .frame(width: 860, height: 640)
      }
      try? await Task.sleep(nanoseconds: 2_000_000_000)
      onFinish()
    }
  }

  @MainActor
  private static func carouselPage(appDelegate: AppDelegate, tab: VKTab) -> some View {
    VStack(spacing: 24) {
      HStack(spacing: 16) {
        VKMenuPanel(appDelegate: appDelegate)
        Spacer()
      }
      VKSettingsView(initialTab: tab)
        .environmentObject(appDelegate.appState)
    }
    .padding(40)
    .background(Color(white: 0.97))
  }

  private static func secondaryDisplay() -> NSScreen? {
    let screens = NSScreen.screens
    if screens.count >= 2 {
      return screens.first(where: { $0 != NSScreen.main }) ?? screens[1]
    }
    return screens.first
  }

  // MARK: - Render helpers

  @MainActor
  private static func snapshotHosting<V: View>(
    _ view: V,
    size: CGSize,
    scale: CGFloat,
    file: URL
  ) {
    let host = NSHostingController(rootView: view)
    let pixelW = size.width * scale
    let pixelH = size.height * scale
    host.view.frame = NSRect(x: 0, y: 0, width: pixelW, height: pixelH)
    host.view.setBoundsSize(NSSize(width: pixelW, height: pixelH))

    let window = NSWindow(
      contentRect: NSRect(x: -10000, y: -10000, width: pixelW, height: pixelH),
      styleMask: [.borderless],
      backing: .buffered,
      defer: false
    )
    window.backgroundColor = NSColor(white: 0.96, alpha: 1)
    window.contentViewController = host
    window.setContentSize(NSSize(width: pixelW, height: pixelH))
    window.orderFrontRegardless()

    for _ in 0..<6 {
      host.view.layoutSubtreeIfNeeded()
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))
    }

    guard let rep = host.view.bitmapImageRepForCachingDisplay(in: host.view.bounds) else {
      fputs("MarketingSnapshot: snapshot failed \(file.lastPathComponent)\n", stderr)
      window.orderOut(nil)
      return
    }
    host.view.cacheDisplay(in: host.view.bounds, to: rep)
    if let png = rep.representation(using: .png, properties: [:]) {
      try? png.write(to: file)
      print("MarketingSnapshot: \(file.path)")
    }
    window.orderOut(nil)
  }

  @MainActor
  private static func snapshotFrontPanel() -> NSImage? {
    for w in NSApp.windows {
      guard w.isVisible, w.className.contains("Panel") || w.level == .floating else { continue }
      guard let view = w.contentView else { continue }
      view.layoutSubtreeIfNeeded()
      let bounds = view.bounds
      guard let rep = view.bitmapImageRepForCachingDisplay(in: bounds) else { continue }
      view.cacheDisplay(in: bounds, to: rep)
      let img = NSImage(size: bounds.size)
      img.addRepresentation(rep)
      return img
    }
    return nil
  }

  private static func savePNG(_ image: NSImage, to url: URL) {
    guard let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else { return }
    try? png.write(to: url)
  }
}
#endif
