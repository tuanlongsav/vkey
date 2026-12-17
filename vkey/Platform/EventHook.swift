import ApplicationServices
import Cocoa
import Defaults
import Foundation
import os.log

private let hookLog = OSLog(subsystem: "dev.longht.vkey", category: "EventHook")

// EventHook manages the global CGEvent tap and routes keyboard/mouse events
// through InputProcessor, SecureInputMonitor, RemoteInputPolicy, and ModifierHotkeyTracker.
class EventHook {

  var eventTap: CFMachPort?
  private var runLoopSource: CFRunLoopSource?
  var inputProcessor: InputProcessor
  var processing = false
  weak var appState: AppState?

  /// Tracks how many times the tap has been auto-recovered.
  var tapRecoveryCount = 0

  /// v3.2: cache trạng thái quyền Accessibility — false → passthrough ngay, không gọi AX.
  var trustedCache = true

  private var tapSetupRetries = 0
  var onTapSetupFailed: (() -> Void)?

  /// PID đích của event gần nhất (cache bundle ID để tránh lookup lặp).
  var lastEventTargetPID: pid_t = 0
  var lastEventTargetBundleId: String?

  // MARK: - Extracted Subsystems

  let secureInputMonitor = SecureInputMonitor()
  private var remoteInputPolicy = RemoteInputPolicy()
  private var modifierHotkeyTracker = ModifierHotkeyTracker()
  /// 6.0: chạm-thả một phím bổ trợ (⌃ hoặc ⌥) giữa từ → giữ nguyên từ đang gõ.
  private var keepWordTracker = ModifierHotkeyTracker()

  /// Kết quả `standsAsideForRemoteDesktop` gần nhất (đồng bộ trên main thread).
  private(set) var lastStandsAsideForRemoteDesktop = false

  // MARK: - Compatibility Accessors (for tests & watchdog)

  var secureInputOwnerPID: pid_t? {
    get { secureInputMonitor.ownerPID }
    set { secureInputMonitor.ownerPID = newValue }
  }

  var modifierArmedMask: UInt64 {
    get { modifierHotkeyTracker.armedMask }
    set { modifierHotkeyTracker.armedMask = newValue }
  }

  var lastUserInputWasRemote: Bool {
    remoteInputPolicy.lastUserInputWasRemote
  }

  static var remoteDesktopViewerBundles: Set<String> {
    AppCompatibilityRegistry.remoteDesktopViewerBundles
  }

  // MARK: - Init & Lifecycle

  init(inputProcessor: InputProcessor) {
    self.inputProcessor = inputProcessor
    syncHardwareShiftFromSystem()
  }

  deinit {
    destroy()
  }

  /// Đồng bộ trạng thái Shift phần cứng vào `inputProcessor.hardwareShiftDown`.
  func syncHardwareShiftFromSystem() {
    inputProcessor.hardwareShiftDown = RemoteInputPolicy.resyncedShiftState(
      lastInputWasRemote: remoteInputPolicy.lastUserInputWasRemote,
      hidShiftDown: CGEventSource.flagsState(.hidSystemState).contains(.maskShift))
  }

  /// Bật lại tap sau khi hệ thống vô hiệu nó, rồi resync bộ đệm & Shift.
  func recoverTap() {
    guard let eventTap else { return }
    CGEvent.tapEnable(tap: eventTap, enable: true)
    resyncAfterTapGap()
    tapRecoveryCount += 1
  }

  /// Sau khoảng tap tắt: bỏ từ đang gõ dở, huỷ chờ viết hoa, đọc lại Shift phần cứng.
  func resyncAfterTapGap() {
    inputProcessor.newWord()
    inputProcessor.resetSentenceCapitalizeState()
    resetModifierGestures(currentMods: CGEventSource.flagsState(.hidSystemState).rawValue)
    syncHardwareShiftFromSystem()
  }

  func setEnabled(_ value: Bool) {
    // v4.22: chỉ reset khi trạng thái THẬT SỰ đổi.
    let changed = self.processing != value
    self.processing = value
    if changed {
      inputProcessor.newWord()
      keepWordTracker.reset()
    }
  }

  func isTrusted(prompt: Bool = true) -> Bool {
    let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt as CFBoolean]
    return AXIsProcessTrustedWithOptions(options as CFDictionary?)
  }

  func destroy() {
    if let eventTap = eventTap {
      CFMachPortInvalidate(eventTap)
      unregisterEventTap(eventTap)
    }
  }

  /// v3.2: quyền Accessibility bị thu hồi → tháo tap ngay để không kẹt input hệ thống.
  func suspendAfterRevocation() {
    trustedCache = false
    if let eventTap = eventTap {
      CGEvent.tapEnable(tap: eventTap, enable: false)
      CFMachPortInvalidate(eventTap)
      unregisterEventTap(eventTap)
    }
  }

  func setupEventTap(give appState: AppState) {
    if eventTap != nil {
      self.appState = appState
      return
    }

    let eventMask =
      (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.flagsChanged.rawValue)
      | (1 << CGEventType.leftMouseDown.rawValue) | (1 << CGEventType.rightMouseDown.rawValue)
      | (1 << CGEventType.otherMouseDown.rawValue)  // chỉ để huỷ phím tắt chỉ-modifier

    guard
      let eventTap = CGEvent.tapCreate(
        tap: .cgSessionEventTap,
        place: .headInsertEventTap,
        options: .defaultTap,
        eventsOfInterest: CGEventMask(eventMask),
        callback: eventTapCallback,
        userInfo: UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
      )
    else {
      os_log("Failed to create event tap", log: hookLog, type: .error)
      if tapSetupRetries < 3 {
        tapSetupRetries += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
          self?.setupEventTap(give: appState)
        }
      } else {
        tapSetupRetries = 0
        onTapSetupFailed?()
      }
      return
    }

    tapSetupRetries = 0
    let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
    CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
    CGEvent.tapEnable(tap: eventTap, enable: true)
    self.eventTap = eventTap
    self.runLoopSource = runLoopSource
    self.appState = appState
    self.trustedCache = true
    syncHardwareShiftFromSystem()
  }

  func unregisterEventTap(_ eventTap: CFMachPort) {
    resetModifierGestures()
    if let source = self.runLoopSource {
      CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
    }
    self.runLoopSource = nil
    self.eventTap = nil
  }

  // MARK: - Remote Desktop Stand-Aside & Policy Bridges

  @discardableResult
  func updateRemoteDesktopStandAside(frontmostBundle: String?) -> Bool {
    let standsAside = RemoteInputPolicy.standsAsideForRemoteDesktop(
      frontmostBundle: frontmostBundle,
      userState: frontmostBundle.flatMap { appState?.smartSwitchConfig(for: $0)?.state })
    guard lastStandsAsideForRemoteDesktop != standsAside else { return standsAside }
    lastStandsAsideForRemoteDesktop = standsAside
    inputProcessor.newWord()
    inputProcessor.resetSentenceCapitalizeState()
    resetModifierGestures()
    if let appState {
      DispatchQueue.main.async { appState.remoteDesktopStandAside = standsAside }
    }
    return standsAside
  }

  func isUserInput(_ event: CGEvent) -> Bool {
    remoteInputPolicy.isUserInput(event)
  }

  /// GĐ3: keyDown có cần chụp AX đồng bộ (`Focused.snapshot`) trên tap thread không.
  ///
  /// Đo (Tools/probe/README.md, "GĐ3"): mỗi lần chụp chẹn tap hàng mili giây ngay cả khi
  /// vkey đang tắt gõ. Không cần khi:
  /// - phím có ⌘ / ⌃ / ⌥: `InputProcessor.handleEvent` chỉ `newWord()` rồi cho đi thẳng,
  ///   không phát chữ, nên trục NFC/NFD và chiến lược gửi không dùng tới; ⌘ còn kích
  ///   `refreshAsync` làm mới focus ở nền;
  /// - vkey tắt gõ và Smart Switch tắt: không ai đọc bundle hay phân loại ô của phím này.
  ///   Bật gõ lại thì phím kế tiếp chụp lại.
  static func needsKeystrokeSnapshot(
    processing: Bool, smartSwitchEnabled: Bool, flags: CGEventFlags
  ) -> Bool {
    if flags.contains(.maskCommand) || flags.contains(.maskControl)
      || flags.contains(.maskAlternate)
    {
      return false
    }
    return processing || smartSwitchEnabled
  }

  fileprivate func resetModifierGestures(currentMods: UInt64? = nil) {
    let trackedMods = currentMods.map { $0 & ModifierHotkeyTracker.trackedModifierMask }
    modifierHotkeyTracker.reset(currentMods: trackedMods)
    keepWordTracker.reset(currentMods: trackedMods)
  }

  @discardableResult
  func handleModifierOnlyHotkey(
    type: CGEventType,
    currentMods: UInt64,
    modifierTarget: UInt64,
    now: TimeInterval = ProcessInfo.processInfo.systemUptime
  ) -> Bool {
    modifierHotkeyTracker.handle(
      type: type, currentMods: currentMods, modifierTarget: modifierTarget, now: now)
  }

  /// Chạm-thả đúng phím `keepTarget` (không kèm phím nào khác) → `true`. Trùng phím tắt
  /// chuyển Việt/Anh thì nhường phím tắt (không bao giờ bắn).
  func handleKeepWordTap(
    type: CGEventType,
    currentMods: UInt64,
    keepTarget: UInt64,
    toggleTarget: UInt64,
    now: TimeInterval = ProcessInfo.processInfo.systemUptime
  ) -> Bool {
    let target = keepTarget == toggleTarget ? 0 : keepTarget
    return keepWordTracker.handle(
      type: type, currentMods: currentMods, modifierTarget: target, armsOnlyFromRest: true,
      now: now)
  }

  func reconcileSecureInput(systemFlag: Bool, lockShown: Bool) -> Bool {
    secureInputMonitor.reconcile(systemFlag: systemFlag, lockShown: lockShown)
  }

  func secureInputWarningHolder(systemFlag: Bool) -> String? {
    secureInputMonitor.warningHolder(systemFlag: systemFlag)
  }

  func shouldShowSecureInputNotice(
    holder: String, previousHolder: String?, typingEnabled: Bool
  ) -> Bool {
    secureInputMonitor.shouldShowNotice(
      holder: holder, previousHolder: previousHolder, typingEnabled: typingEnabled)
  }
}

// MARK: - Event Tap Callback

/// Bọc toàn bộ xử lý trong `autoreleasepool` vì callback chạy như source của main run loop
/// trên app menu bar (không xả AppKit pool khi người dùng gõ ở app khác).
func eventTapCallback(
  proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
  guard HotPathMeter.isEnabled, let refcon else {
    return autoreleasepool {
      handleTapEvent(type: type, event: event, refcon: refcon)
    }
  }
  let processing = Unmanaged<EventHook>.fromOpaque(refcon).takeUnretainedValue().processing
  return HotPathMeter.measure(type: type, processing: processing) {
    autoreleasepool {
      handleTapEvent(type: type, event: event, refcon: refcon)
    }
  }
}

private func handleTapEvent(
  type: CGEventType, event: CGEvent, refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
  guard let refcon else { return Unmanaged.passUnretained(event) }
  let eventHook = Unmanaged<EventHook>.fromOpaque(refcon).takeUnretainedValue()

  // Auto-recover when macOS disables the event tap
  if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
    let stillTrusted = AXIsProcessTrusted()
    eventHook.trustedCache = stillTrusted
    if stillTrusted, eventHook.eventTap != nil {
      eventHook.recoverTap()
      #if DEBUG
      print("[vkey] Event tap was disabled by system (\(type == .tapDisabledByTimeout ? "timeout" : "user input")), auto-recovered (count: \(eventHook.tapRecoveryCount))")
      #endif
    }
    return Unmanaged.passUnretained(event)
  }

  if !eventHook.trustedCache {
    return Unmanaged.passUnretained(event)
  }

  // Phím người dùng vkey đã hoãn rồi tự phát lại (T2): đã xử lý xong, cho đi thẳng.
  if event.getIntegerValueField(.eventSourceUserData) == EventSimulator.replayedKeyMarker {
    return Unmanaged.passUnretained(event)
  }

  if !eventHook.isUserInput(event) {
    return Unmanaged.passUnretained(event)
  }

  if type == .flagsChanged {
    eventHook.inputProcessor.hardwareShiftDown = event.flags.contains(.maskShift)
  }

  let input = eventHook.inputProcessor

  // ── Secure Input ──────────────────────────────────────────────────────────
  let rawSecureInput = CGSIsSecureEventInputSet()
  let frontmostApp = NSWorkspace.shared.frontmostApplication
  let frontmostBundle = frontmostApp?.bundleIdentifier

  let isSecureInput = eventHook.secureInputMonitor.evaluateForEvent(
    systemFlag: rawSecureInput,
    frontmostApp: frontmostApp
  )

  if let appState = eventHook.appState, appState.secureInputActive != isSecureInput {
    if isSecureInput {
      input.newWord()
    }
    DispatchQueue.main.async {
      appState.secureInputActive = isSecureInput
    }
  }

  if isSecureInput {
    eventHook.resetModifierGestures(currentMods: event.flags.rawValue)
    return Unmanaged.passUnretained(event)
  }

  // ── Remote Desktop Stand-Aside ────────────────────────────────────────────
  if eventHook.updateRemoteDesktopStandAside(frontmostBundle: frontmostBundle) {
    eventHook.resetModifierGestures(currentMods: event.flags.rawValue)
    return Unmanaged.passUnretained(event)
  }

  // ── Modifier-only Hotkey ──────────────────────────────────────────────────
  let flags = HotPathFlags.current
  let toggleTarget = UInt64(flags.modifierOnlyToggleHotkey)
  let currentMods = event.flags.rawValue & ModifierHotkeyTracker.trackedModifierMask
  if eventHook.handleModifierOnlyHotkey(
    type: type, currentMods: currentMods, modifierTarget: toggleTarget),
    let appState = eventHook.appState
  {
    DispatchQueue.main.async {
      appState.setEnabledByUser(!appState.enabled)
    }
  }

  // ── Chạm phím bổ trợ: giữ nguyên từ đang gõ (6.0, mặc định tắt) ──────────────
  // Luôn gọi (kể cả khi tắt) để tracker biết modifier đang giữ: bật công tắc giữa chừng
  // khi đang giữ ⌃/⌥ không làm lần thả đó thành "chạm".
  let keepMask = flags.keepWordModifier
  let keepTarget = KeepWordModifier.isValid(keepMask) ? UInt64(keepMask) : 0
  if eventHook.handleKeepWordTap(
    type: type,
    currentMods: currentMods,
    keepTarget: keepTarget, toggleTarget: toggleTarget),
    eventHook.processing
  {
    input.keepCurrentWordAsTyped()
  }

  // ── Focus Tracking & Smart Switch ─────────────────────────────────────────
  // ⚠️ v4.28: chụp AX trước → phân giải activeApp ưu tiên bundle AX focused element,
  // overlay Spotlight thắng khi Smart Switch bật, event-target chỉ fallback khi AX hụt.
  if let appState = eventHook.appState {
    // Bộ đo GĐ3: trước khi chụp focus, ghi lại phân loại ô / trục / app để đếm số lần
    // chúng đổi giữa một từ (điều kiện (f)(i) ở `Focused.fieldKind`).
    let meterBefore = HotPathMeter.isEnabled && type == .keyDown
      ? (kind: input.focusedFieldKind, nfc: input.usesNFCForFocusedField(), app: input.activeApp)
      : nil
    // GĐ3: phím vkey chắc chắn không xử lý thì không chụp AX đồng bộ (xem
    // `EventHook.needsKeystrokeSnapshot`); bundle / phân loại ô giữ giá trị phím trước.
    var keySnapshot: Focused.FocusSnapshot?
    if type == .keyDown,
       EventHook.needsKeystrokeSnapshot(
         processing: eventHook.processing, smartSwitchEnabled: flags.smartSwitchEnabled,
         flags: event.flags)
    {
      keySnapshot = HotPathMeter.timeFocus { appState.syncFocusedContextForKeystroke() }
    }
    EventSimulator.focusedBundleForCurrentKey = (type == .keyDown) ? keySnapshot?.bundleId : nil

    let isInputInteraction =
      type == .keyDown || type == .leftMouseDown || type == .rightMouseDown
    var resolvedFromFocused: (raw: String, canonical: String)?
    if isInputInteraction {
      let targetPID = pid_t(event.getIntegerValueField(.eventTargetUnixProcessID))
      if targetPID > 0 {
        EventSimulator.axTargetPID = targetPID
        if targetPID != eventHook.lastEventTargetPID {
          eventHook.lastEventTargetPID = targetPID
          eventHook.lastEventTargetBundleId =
            NSRunningApplication(processIdentifier: targetPID)?.bundleIdentifier
        }
      } else {
        EventSimulator.axTargetPID = 0
      }

      var focusedBid = appState.currentFocusedBundleId ?? eventHook.lastEventTargetBundleId
      if flags.smartSwitchEnabled {
        // GĐ3: keyDown đã chụp focus ở trên — overlay (Spotlight…) đọc từ chính snapshot
        // đó thay vì hỏi AX phần tử focus lần hai. Chuột thì vẫn hỏi như cũ.
        let ov = type == .keyDown
          ? keySnapshot?.bundleId.flatMap { AppCompatibilityRegistry.isOverlayBundle($0) ? $0 : nil }
          : HotPathMeter.timeFocus({ AXDirectInjector.focusedOverlayBundle() })
        if let ov { focusedBid = ov }
      }
      if let focusedBid {
        let resolved = AppCompatibilityRegistry.canonicalAppBundle(
          focused: focusedBid, frontmost: frontmostBundle)
        resolvedFromFocused = (focusedBid, resolved)
        if resolved != input.activeApp {
          input.changeActiveApp(resolved)
          appState.noteFocusedBundleId(resolved)
        }
      }
    }

    if let meterBefore {
      HotPathMeter.noteKeyDownFocus(
        fieldKind: input.focusedFieldKind,
        wordInProgress: !input.keys.isEmpty,
        sameApp: meterBefore.app == input.activeApp,
        kindChanged: meterBefore.kind != input.focusedFieldKind,
        axisFlipped: meterBefore.nfc != input.usesNFCForFocusedField())
    }

    var isFocusShiftingKey = false
    if type == .keyDown {
      let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
      if keyCode == 48 || keyCode == 36 || keyCode == 53 || (keyCode >= 123 && keyCode <= 126) {
        isFocusShiftingKey = true
      }
    }

    let isCommandCombo = type == .keyDown && event.flags.contains(.maskCommand)
    if type == .leftMouseDown || type == .rightMouseDown || isFocusShiftingKey || isCommandCombo {
      appState.refreshFocusedBundleIdAsync()
    }

    if flags.smartSwitchEnabled, isInputInteraction,
       let rawFocusedBundleId = appState.currentFocusedBundleId
    {
      if let pair = resolvedFromFocused,
         rawFocusedBundleId == pair.raw || rawFocusedBundleId == pair.canonical
      {
        appState.applySmartSwitchIfNeeded(forCanonicalBundle: pair.canonical)
      } else {
        appState.applySmartSwitchIfNeeded(
          forFocusedBundle: rawFocusedBundleId,
          frontmostBundle: frontmostBundle
        )
      }
    }
  }

  // ── Route to InputProcessor ───────────────────────────────────────────────
  let skipVietnameseIME = frontmostBundle == Bundle.main.bundleIdentifier

  if type == .keyDown && eventHook.processing && !skipVietnameseIME {
    if event.getIntegerValueField(.eventSourceStateID) != 1,
       RemoteInputPolicy.isPrecomposedRemoteText(RemoteInputPolicy.unicodePayload(of: event))
    {
      input.newWord()
      return Unmanaged.passUnretained(event)
    }
    // Phím đi thẳng không được vượt lệnh thay chữ còn dở trên `simulationQueue` (T2).
    return EventSimulator.orderAfterPendingSends(input.handleEvent(event: event))
  } else if type == .leftMouseDown || type == .rightMouseDown {
    input.newWord()
    input.resetSentenceCapitalizeState()
  }

  return Unmanaged.passUnretained(event)
}
