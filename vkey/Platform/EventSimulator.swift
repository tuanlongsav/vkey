//
//  EventSimulator.swift
//  vkey
//
//  Created by KhanhIceTea on 27/3/24.
//

import CoreGraphics
import Foundation
import os
import os.log
import VKeyCore

private let simLog = OSLog(subsystem: "dev.longht.vkey", category: "AXDirect")

class EventSimulator {
  /// Dedicated serial queue for event simulation to avoid blocking the event tap callback.
  private static let simulationQueue = DispatchQueue(
    label: "dev.longht.vkey.eventSimulator", qos: .userInteractive,
    autoreleaseFrequency: .workItem
  )

  /// Expose dispatch helper for callers needing serial CGEvent posts on `simulationQueue`.
  static func simulationQueueAsync(_ block: @escaping () -> Void) {
    enqueue(block)
  }

  // MARK: - Thứ tự phím (T2)

  private struct PendingState {
    /// Việc đã xếp lên `simulationQueue` mà chưa chạy xong.
    var count = 0
    /// Lúc (uptime ns) hàng đợi vừa chạy xong việc cuối.
    var drainedAt: UInt64 = 0
  }

  /// Tăng trên tap thread lúc xếp, giảm trên `simulationQueue` khi việc xong.
  private static let pendingSends = OSAllocatedUnfairLock(initialState: PendingState())

  /// Post là bất đồng bộ: hàng đợi rỗng chưa có nghĩa app đã nhận các phím vừa post. Đo
  /// 11/12/2026, Chrome "Từng phím", nhịp 20 ms, `mayy bay xa`: không chờ thì phím đi
  /// thẳng ngay sau khi hàng đợi rỗng vượt phím vừa phát lại ("Máy bay ax" 4/30), chờ
  /// 20 ms còn 2/30, chờ 50 ms cùng phát lại phím chữ dạng Unicode: 0/30. Phím trong
  /// khoảng này đi qua hàng đợi (đang rỗng, phát ngay). Bảng đo: Tools/probe/README.md.
  nonisolated(unsafe) static var drainGraceNanoseconds: UInt64 = 50_000_000

  static var hasPendingSends: Bool {
    let now = DispatchTime.now().uptimeNanoseconds
    return pendingSends.withLock {
      $0.count > 0 || ($0.drainedAt > 0 && now &- $0.drainedAt < drainGraceNanoseconds)
    }
  }

  /// Mọi việc gửi lên `simulationQueue` đều đi qua đây để đếm việc còn dở.
  private static func enqueue(_ block: @escaping () -> Void) {
    pendingSends.withLock { $0.count += 1 }
    simulationQueue.async {
      block()
      let now = DispatchTime.now().uptimeNanoseconds
      pendingSends.withLock {
        $0.count -= 1
        if $0.count == 0 { $0.drainedAt = now }
      }
    }
  }

  /// Dấu `eventSourceUserData` trên phím người dùng mà vkey hoãn rồi phát lại ("vkeyT2").
  static let replayedKeyMarker: Int64 = 0x766B_6579_5432

  /// Nơi phát phím đã hoãn; test thay bằng bộ ghi để không post event thật.
  nonisolated(unsafe) static var replayPoster: (CGEvent) -> Void = { event in
    event.post(tap: .cgSessionEventTap)
  }

  /// Dựng lại phím người dùng TỪ NGUỒN PRIVATE của vkey, lúc phát. Đo 11/12/2026 (Chrome
  /// "Từng phím"): phát lại bản sao event HID, kể cả đóng timestamp mới, vẫn bị app nhận
  /// lẫn vào giữa các phím thay chữ đã post trước nó; và Chrome còn đảo thứ tự giữa phím
  /// "chỉ mang Unicode" (mã `unicodeOnly` + chuỗi, cách vkey phát chữ) với phím có mã thật
  /// post SAU nó ("Làm việc iđ"). Nên phím CHỮ (chuỗi in được, không ⌘⌃⌥) phát lại đúng dạng
  /// vkey phát chữ; phím khác (Return, Tab, ⌫, mũi tên, phím tắt) giữ mã phím và cờ.
  static func replayEvent(of original: CGEvent) -> CGEvent? {
    let keyDown = original.type != .keyUp
    var length = 0
    var units = [UniChar](repeating: 0, count: 8)
    original.keyboardGetUnicodeString(
      maxStringLength: units.count, actualStringLength: &length, unicodeString: &units)
    let text = Array(units.prefix(length))
    guard let source = privateEventSource() else { return original.copy() }

    if isPlainText(text, flags: original.flags) {
      guard let event = CGEvent(
        keyboardEventSource: source, virtualKey: KeyCode.unicodeOnly, keyDown: keyDown)
      else { return original.copy() }
      applyUnicodePayload(event, units: text)
      return event
    }

    let keyCode = CGKeyCode(truncatingIfNeeded: original.getIntegerValueField(.keyboardEventKeycode))
    guard let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: keyDown)
    else { return original.copy() }
    event.flags = original.flags
    if !text.isEmpty { event.keyboardSetUnicodeString(stringLength: text.count, unicodeString: text) }
    event.setIntegerValueField(
      .keyboardEventAutorepeat, value: original.getIntegerValueField(.keyboardEventAutorepeat))
    return event
  }

  /// Chuỗi in được (không ký tự điều khiển, không vùng phím chức năng U+F700–F8FF) và không
  /// kèm ⌘ ⌃ ⌥: phím gõ chữ, đi được dạng "chỉ mang Unicode".
  static func isPlainText(_ units: [UniChar], flags: CGEventFlags) -> Bool {
    guard !units.isEmpty,
          !flags.contains(.maskCommand), !flags.contains(.maskControl),
          !flags.contains(.maskAlternate)
    else { return false }
    return String(utf16CodeUnits: units, count: units.count).unicodeScalars.allSatisfy {
      $0.value >= 0x20 && $0.value != 0x7F && !(0xF700...0xF8FF).contains($0.value)
        && !CharacterSet.controlCharacters.contains($0)
    }
  }

  /// T2: phím vkey để đi thẳng (`passThrough`) trong lúc `simulationQueue` còn lệnh thay
  /// chữ dở sẽ VƯỢT lệnh đó và rơi vào giữa chữ đang gõ lại. Đo bằng `keyprobe order`
  /// (Tools/probe/README.md): Chrome "Từng phím", nhịp 30 ms, `lmaf vieecj ddi` ra
  /// "Làm vdiệcđi" 30/30 lượt. Khi còn việc dở: nuốt event gốc, phát lại phím đó (đánh
  /// dấu `replayedKeyMarker`) SAU các việc đã xếp, trên chính hàng đợi đó. Phím phát lại
  /// post vào session tap nên được chèn sau tap của vkey, không quay lại engine.
  static func orderAfterPendingSends(_ result: Unmanaged<CGEvent>?) -> Unmanaged<CGEvent>? {
    guard let result, hasPendingSends else { return result }
    guard let original = result.takeUnretainedValue().copy() else { return result }
    os_log("T2: hoãn phím kc=%d", log: simLog, type: .debug,
           Int(original.getIntegerValueField(.keyboardEventKeycode)))
    enqueue {
      guard let event = replayEvent(of: original) else { return }
      event.setIntegerValueField(.eventSourceUserData, value: replayedKeyMarker)
      replayPoster(event)
      // Phím chữ dạng Unicode đi đủ cặp down+up như chữ vkey tự phát: keyDown mã 0 lẻ
      // khiến app tưởng phím A còn đang giữ. keyUp thật của phím gốc đã tới app trước đó.
      if event.getIntegerValueField(.keyboardEventKeycode) == Int64(KeyCode.unicodeOnly),
         event.type == .keyDown, let up = event.copy()
      {
        up.type = .keyUp
        replayPoster(up)
      }
    }
    return nil
  }

  /// Nguồn `.privateState` DÙNG CHUNG cho mọi phím vkey tự phát.
  /// Tạo mới mỗi lần gửi sẽ rò 16 KB shared memory trong SkyLight (`CGSEventSourceCache`).
  static func privateEventSource() -> CGEventSource? {
    privateSourceLock.lock()
    defer { privateSourceLock.unlock() }
    if let source = sharedPrivateSource { return source }
    sharedPrivateSource = CGEventSource(stateID: .privateState)
    return sharedPrivateSource
  }

  private static let privateSourceLock = NSLock()
  nonisolated(unsafe) private static var sharedPrivateSource: CGEventSource?

  /// Hộp thư một chiều từ tap thread cho PID đích; chụp đồng bộ lúc vào `sendReplacement`.
  nonisolated(unsafe) static var axTargetPID: pid_t = 0
  /// Hộp thư một chiều từ tap thread cho bundle đang focus của phím hiện tại (từ `keySnapshot`).
  /// Khi khác `nil` và không thuộc overlay, `sendReplacement` bỏ qua 4 lời gọi AX của
  /// `AXDirectInjector.overlaySearchIsFocused()`.
  nonisolated(unsafe) static var focusedBundleForCurrentKey: String?

  static func shouldProbeOverlaySearch(
    strategy: SendingStrategy,
    focusedBundleForCurrentKey: String?
  ) -> Bool {
    if case .axDirect = strategy { return false }
    if let bid = focusedBundleForCurrentKey {
      return AppCompatibilityRegistry.isOverlayBundle(bid)
    }
    return true
  }

  // MARK: - Test recording

  /// Một lần phát phím tổng hợp, ghi lại thay cho CGEvent khi chạy test.
  enum RecordedOutput: Equatable, CustomStringConvertible {
    /// `sendReplacement` (sau chuẩn hoá NFC/NFD của transport; `strategy` là chiến lược
    /// bên gọi chọn — khi test, không dò overlay đang focus trên máy thật).
    case replacement(backspaceCount: Int, text: String, strategy: SendingStrategy, normalizeToNFC: Bool)
    case backspace(Int)
    case optionBackspace
    case string(String)

    var description: String {
      switch self {
      case .replacement(let bs, let text, let strategy, let nfc):
        return "replacement(bs=\(bs), \"\(text)\" [\(text.unicodeScalars.count) scalar], \(strategy), nfc=\(nfc))"
      case .backspace(let n): return "backspace(\(n))"
      case .optionBackspace: return "optionBackspace"
      case .string(let s): return "string(\"\(s)\" [\(s.unicodeScalars.count) scalar])"
      }
    }
  }

  /// Bộ ghi thread-safe; chỉ tồn tại khi chạy test (`nil` trong app thật → post CGEvent).
  final class OutputRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [RecordedOutput] = []

    func append(_ entry: RecordedOutput) {
      lock.lock()
      entries.append(entry)
      lock.unlock()
    }

    func drain() -> [RecordedOutput] {
      lock.lock()
      defer { lock.unlock() }
      let out = entries
      entries.removeAll()
      return out
    }
  }

  static let testRecorder: OutputRecorder? =
    RuntimeEnvironment.isRunningTests ? OutputRecorder() : nil

  /// Chờ `simulationQueue` chạy hết việc đã xếp rồi lấy (và xoá) mọi phím đã ghi.
  static func drainRecordedOutputForTests() -> [RecordedOutput] {
    simulationQueue.sync {}
    return testRecorder?.drain() ?? []
  }

  /// Hardcoded macOS virtual key codes used by the simulator.
  enum KeyCode {
    static let delete: CGKeyCode = 0x33         // Backspace / Delete-Left
    static let forwardDelete: CGKeyCode = 0x75  // Xoá suggestion auto-select
    static let leftOption: CGKeyCode = 0x3A     // Left Option (Option+Backspace)

    /// Mã phím hợp lệ 7-bit cho event CHỈ mang chuỗi Unicode (giữ 0 = phím A;
    /// 0xFF/F16..F20 bị AppKit/Blink bỏ im lặng).
    static let unicodeOnly: CGKeyCode = 0
  }

  /// Gắn chuỗi Unicode lên một event phím, kèm mã phím và cờ chuẩn.
  static func applyUnicodePayload(_ event: CGEvent, units: [UniChar]) {
    event.setIntegerValueField(.keyboardEventKeycode, value: Int64(KeyCode.unicodeOnly))
    event.flags = .maskNonCoalesced
    event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
  }

  static func unicodeUnits(for char: Character) -> [UniChar] {
    String(char).utf16.map { UniChar($0) }
  }

  /// Dựng cặp event keyDown/keyUp mang payload Unicode và post tới `tap`.
  @discardableResult
  private static func postUnicodeUnits(
    _ units: [UniChar],
    source: CGEventSource,
    tap: CGEventTapLocation
  ) -> Bool {
    guard
      let downEvent = CGEvent(
        keyboardEventSource: source, virtualKey: KeyCode.unicodeOnly, keyDown: true),
      let upEvent = CGEvent(
        keyboardEventSource: source, virtualKey: KeyCode.unicodeOnly, keyDown: false)
    else {
      return false
    }
    applyUnicodePayload(downEvent, units: units)
    applyUnicodePayload(upEvent, units: units)
    downEvent.post(tap: tap)
    upEvent.post(tap: tap)
    return true
  }

  // MARK: - Low-level CGEvent Posting

  @discardableResult
  static func sendBackspace(
    _ count: Int,
    source: CGEventSource? = nil,
    delayMicroseconds: UInt32 = 0
  ) -> Bool {
    guard count > 0 else { return true }
    if let testRecorder {
      testRecorder.append(.backspace(count))
      return true
    }

    let eventSource = source ?? CGEventSource(stateID: .combinedSessionState)

    guard
      let source = eventSource,
      let downEvent = CGEvent(keyboardEventSource: source, virtualKey: KeyCode.delete, keyDown: true),
      let upEvent = CGEvent(keyboardEventSource: source, virtualKey: KeyCode.delete, keyDown: false)
    else {
      return false
    }

    downEvent.flags = .maskNonCoalesced
    upEvent.flags = .maskNonCoalesced

    for index in 0..<count {
      downEvent.post(tap: .cgSessionEventTap)
      upEvent.post(tap: .cgSessionEventTap)

      if delayMicroseconds > 0 && index < count - 1 {
        usleep(delayMicroseconds)
      }
    }
    return true
  }

  @discardableResult
  static func sendOptionBackspace(source: CGEventSource? = nil) -> Bool {
    if let testRecorder {
      testRecorder.append(.optionBackspace)
      return true
    }
    let eventSource = source ?? CGEventSource(stateID: .combinedSessionState)
    guard let source = eventSource else { return false }

    if let optionDown = CGEvent(
      keyboardEventSource: source, virtualKey: KeyCode.leftOption, keyDown: true)
    {
      optionDown.flags = .maskAlternate
      optionDown.post(tap: .cgSessionEventTap)
    }

    if let bsDown = CGEvent(
      keyboardEventSource: source, virtualKey: KeyCode.delete, keyDown: true)
    {
      bsDown.flags = [.maskAlternate, .maskNonCoalesced]
      bsDown.post(tap: .cgSessionEventTap)
    }
    if let bsUp = CGEvent(
      keyboardEventSource: source, virtualKey: KeyCode.delete, keyDown: false)
    {
      bsUp.flags = [.maskAlternate, .maskNonCoalesced]
      bsUp.post(tap: .cgSessionEventTap)
    }

    if let optionUp = CGEvent(
      keyboardEventSource: source, virtualKey: KeyCode.leftOption, keyDown: false)
    {
      optionUp.flags = []
      optionUp.post(tap: .cgSessionEventTap)
    }

    return true
  }

  @discardableResult
  static func sendString(_ str: String, source: CGEventSource? = nil) -> Bool {
    guard !str.isEmpty else { return true }
    if let testRecorder {
      testRecorder.append(.string(str))
      return true
    }

    let uniChars = str.utf16.map { UniChar($0) }
    guard let source = source ?? CGEventSource(stateID: .combinedSessionState) else {
      return false
    }
    return postUnicodeUnits(uniChars, source: source, tap: .cgSessionEventTap)
  }

  @discardableResult
  static func sendStringStepByStep(
    _ str: String,
    source: CGEventSource? = nil,
    delayMicroseconds: UInt32 = 500
  ) -> Bool {
    guard !str.isEmpty else { return true }
    if let testRecorder {
      testRecorder.append(.string(str))
      return true
    }

    guard let source = source ?? CGEventSource(stateID: .combinedSessionState) else {
      return sendString(str)
    }

    var createdAnyEvent = false
    let chars = Array(str)
    for (index, char) in chars.enumerated() {
      let uniChars = unicodeUnits(for: char)
      guard !uniChars.isEmpty else { continue }

      if postUnicodeUnits(uniChars, source: source, tap: .cgSessionEventTap) {
        createdAnyEvent = true
      }

      if delayMicroseconds > 0 && index < chars.count - 1 {
        usleep(delayMicroseconds)
      }
    }
    return createdAnyEvent
  }

  /// Fallback khi AX fail 3 lần: ForwardDelete xoá suggestion → backspace chậm → text từng ký tự qua HID tap.
  private static func sendSpotlightFallback(
    backspaceCount: Int, diffChars: [Character], source: CGEventSource
  ) {
    os_log(
      "axDirect: fallback synthetic (HID tap), bs=%d diff=%d",
      log: simLog, type: .default, backspaceCount, diffChars.count)
    func postHID(_ event: CGEvent?) {
      guard let event else { return }
      event.flags = .maskNonCoalesced
      event.post(tap: .cghidEventTap)
    }
    postHID(CGEvent(keyboardEventSource: source, virtualKey: KeyCode.forwardDelete, keyDown: true))
    postHID(CGEvent(keyboardEventSource: source, virtualKey: KeyCode.forwardDelete, keyDown: false))
    usleep(3000)
    for _ in 0..<backspaceCount {
      postHID(CGEvent(keyboardEventSource: source, virtualKey: KeyCode.delete, keyDown: true))
      postHID(CGEvent(keyboardEventSource: source, virtualKey: KeyCode.delete, keyDown: false))
      usleep(1000)
    }
    if backspaceCount > 0 { usleep(5000) }
    for ch in diffChars {
      let units = unicodeUnits(for: ch)
      guard !units.isEmpty else { continue }
      postUnicodeUnits(units, source: source, tap: .cghidEventTap)
      usleep(1000)
    }
  }

  // MARK: - Replacement Dispatch

  static func sendReplacement(
    backspaceCount: Int,
    diffChars rawDiffChars: [Character],
    strategy: SendingStrategy,
    normalizeToNFC: Bool
  ) {
    let diffChars = TextDiff.emittedCharacters(rawDiffChars, normalizeToNFC: normalizeToNFC)
    // Chụp PID đích đồng bộ ngay trên tap thread trước khi async xuống `simulationQueue`.
    let targetPID = axTargetPID
    guard backspaceCount + diffChars.count > 0 else { return }

    if let testRecorder {
      testRecorder.append(.replacement(
        backspaceCount: backspaceCount, text: String(diffChars),
        strategy: strategy, normalizeToNFC: normalizeToNFC))
      return
    }

    var effectiveStrategy = strategy
    if Self.shouldProbeOverlaySearch(
      strategy: strategy, focusedBundleForCurrentKey: focusedBundleForCurrentKey),
      AXDirectInjector.overlaySearchIsFocused()
    {
      effectiveStrategy = .axDirect
    }

    switch effectiveStrategy {
    case .batch:
      guard let source = privateEventSource() else { return }
      enqueue {
        sendBackspace(backspaceCount, source: source, delayMicroseconds: 0)
        sendString(String(diffChars), source: source)
      }

    case .stepByStep:
      guard let source = privateEventSource() else { return }
      enqueue {
        sendBackspace(backspaceCount, source: source, delayMicroseconds: 2000)
        usleep(3000)
        sendStringStepByStep(String(diffChars), source: source, delayMicroseconds: 2000)
        usleep(3000)
      }

    case .axDirect:
      enqueue {
        for attempt in 0..<3 {
          if attempt > 0 { usleep(5000) }
          if AXDirectInjector.axDirectReplace(
            backspaceCount: backspaceCount, insert: String(diffChars),
            usesNFC: normalizeToNFC, targetPID: targetPID)
          {
            return
          }
        }
        if let source = privateEventSource() {
          sendSpotlightFallback(
            backspaceCount: backspaceCount, diffChars: diffChars, source: source)
        }
      }

    case .hybrid(let backspaceDelay):
      guard let source = privateEventSource() else { return }
      enqueue {
        sendBackspace(backspaceCount, source: source, delayMicroseconds: backspaceDelay)
        sendString(String(diffChars), source: source)
      }
    }
  }
}
