import Cocoa
import Defaults
import Foundation
import os.log
import UserNotifications

extension Notification.Name {
  static let vkeyOnboardingDidComplete = Notification.Name("vkeyOnboardingDidComplete")
}

// AppDelegate manages the application lifecycle and coordinates background services.
class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject, UNUserNotificationCenterDelegate {

  @Published var appState = AppState()
  @Published var isTrusted = false

  private let windowCoordinator = WindowCoordinator()
  private var accessibilityWatchdog: AccessibilityWatchdog?

  func applicationWillFinishLaunching(_ notification: Notification) {
    // vkey ưu tiên tiếng Việt — dialog Sparkle và NSAlert hệ thống lấy chuỗi từ vi.lproj.
    UserDefaults.standard.set(["vi", "en"], forKey: "AppleLanguages")
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    FontRegistration.register()

    #if DEBUG
    if MarketingSnapshotExporter.isRequested {
      NSApp.setActivationPolicy(.regular)
      Task { @MainActor in
        MarketingSnapshotExporter.run(appDelegate: self)
      }
      return
    }
    #endif

    NSApp.setActivationPolicy(.accessory)

    // 6.0: Shortcuts + `vkey://` (URL cần công tắc, xem `AppCommands.swift`).
    AppCommandCenter.appState = appState
    AppCommandCenter.installURLHandler()
    // 6.2: menu Dịch vụ › "vkey: Thêm vào từ điển cá nhân" (học XKey 1.2.25).
    VKServicesProvider.install()

    if let img = NSImage(named: "Cficon") {
      NSApplication.shared.applicationIconImage = img
    }

    UNUserNotificationCenter.current().delegate = self
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }

    // Wire Toggle HUD observer outside AppState
    appState.onToggleHUD = { isEnabled in
      ToggleHUDWindow.shared.show(isEnabled: isEnabled)
    }
    appState.onUnknownSyllableNotice = { word, suggestions in
      let message = suggestions.isEmpty
        ? "Không phải âm tiết tiếng Việt."
        : "Không phải âm tiết tiếng Việt. Gợi ý: \(suggestions.joined(separator: ", "))"
      NoticeHUDWindow.shared.show(message: message, title: "Từ lạ: \(word)")
    }

    StartupMigrations.runAll()
    Focused.setupAXTimeout(0.1)

    DispatchQueue.global(qos: .background).async {
      let deleted = UserDataMigration.cleanupOldBackups()
      if deleted > 0 {
        os_log("AppDelegate: cleaned %{public}d old backup files", log: .default, type: .info, deleted)
      }
    }

    NotificationCenter.default.addObserver(
      self,
      selector: #selector(onboardingDidComplete),
      name: .vkeyOnboardingDidComplete,
      object: nil
    )

    let watchdog = AccessibilityWatchdog(
      appState: appState,
      isCurrentlyTrusted: { [weak self] in self?.isTrusted ?? false },
      onTrustStatusChanged: { [weak self] trusted in self?.isTrusted = trusted },
      onBecameTrusted: { [weak self] in self?.setupTrustedSession() }
    )
    self.accessibilityWatchdog = watchdog

    appState.eventHook.onTapSetupFailed = { [weak watchdog] in
      watchdog?.showAccessibilityHelpAlert()
    }

    // Chụp phiên bản lần chạy trước TRƯỚC khi `setupTrustedSession()` ghi đè.
    let versionBeforeLaunch = Defaults[.currentVersion]

    checkTrustStatus()

    if isTrusted {
      setupTrustedSession()
    } else if appState.isNewAppVersion() {
      openUpgradeNewVersion()
    } else {
      openOnboarding()
    }

    if !isTrusted {
      watchdog.restartTrustCheckLoop()
    }

    Updater.configureOnLaunch()
    LexiconManager.shared.checkAndPromptForDictionaryUpdate()
    // Nạp sẵn từ điển tự sửa + bảng gập dấu + tín hiệu cá nhân ở nền: lần tự sửa đầu khỏi phải chờ.
    DispatchQueue.global(qos: .utility).async {
      let all = StartupTrace.begin("warm-up")
      StartupTrace.measure("autocorrect-dictionary") { AutocorrectDictionary.shared.warmUp() }
      StartupTrace.measure("suggestion-service") { SuggestionService.shared.warmUp() }
      StartupTrace.measure("personal-usage") { UsageStatistics.shared.rebuildPersonalUsageNow() }
      StartupTrace.end(all)
    }
    runWeeklyFeedbackIfDue()
    UserDataMigration.handleVersionChange(previousVersion: versionBeforeLaunch)
  }

  private func runWeeklyFeedbackIfDue() {
    guard Defaults[.autoPersonalDictFeedback] else { return }

    let weekId = WeekId.current()
    guard Defaults[.lastFeedbackWeekId] != weekId else { return }

    DispatchQueue.global(qos: .utility).async {
      _ = UsageStatistics.shared.performWeeklyFeedback()
      DispatchQueue.main.async {
        Defaults[.lastFeedbackWeekId] = weekId
      }
    }
  }

  func checkTrustStatus() {
    isTrusted = appState.eventHook.isTrusted(prompt: false)
  }

  func setupTrustedSession() {
    isTrusted = true
    appState.storeTrustedAppVersion()
    HotPathMeter.startIfEnabled()
    appState.eventHook.setupEventTap(give: appState)
    appState.setEnabled(set: Defaults[.lastUserEnabled])
    accessibilityWatchdog?.startRevocationWatchdog()
  }

  @objc func onboardingDidComplete() {
    checkTrustStatus()
    if isTrusted {
      setupTrustedSession()
    }
    windowCoordinator.closeOnboardingWindows()
  }

  @objc func openOnboarding() {
    windowCoordinator.openOnboarding(appState: appState)
  }

  @objc func openUpgradeNewVersion() {
    windowCoordinator.openUpgradeNewVersion(appState: appState)
  }

  @objc func openDonate() {
    windowCoordinator.openDonate()
  }

  func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  func applicationWillTerminate(_ aNotification: Notification) {
    accessibilityWatchdog?.stopAll()
    LexiconManager.shared.cancelInFlightDownloads()
    appState.eventHook.destroy()
    UsageStatistics.shared.flushSynchronously()
  }

  // MARK: - UNUserNotificationCenterDelegate

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .sound])
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    if response.notification.request.identifier.hasPrefix("vkey-update-") {
      Updater.checkForUpdates(manual: true)
    }
    completionHandler()
  }
}
