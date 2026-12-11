//
//  HotPathMeter.swift
//  vkey
//
//  GĐ3 (12/2026): bộ đo đường nóng của event tap — thời gian callback, số message
//  AX mỗi phím, số lần macOS tắt tap, số lần trục NFC/NFD lật giữa một từ.
//
//  Tắt mặc định. Bật cho bản đang chạy (đọc một lần lúc mở app):
//    defaults write <bundle id> debug-hot-path-meter -bool true
//  rồi mở lại app. Điều khiển bằng thông báo Darwin:
//    notifyutil -p dev.longht.vkey.hotpath.reset   # xoá số đã gom
//    notifyutil -p dev.longht.vkey.hotpath.dump    # ghi tóm tắt ra /tmp/vkey-hotpath.txt
//  Chỉ ghi thời gian và số đếm, KHÔNG ghi phím hay chữ nào.
//

import CoreGraphics
import Foundation
import notify
import os

/// Bộ gom số thuần (không đụng hệ thống) — test được, chỉ dùng trên một luồng.
final class HotPathRecorder {
  enum Kind: Int, CaseIterable {
    case keyDownOn, keyDownOff, synthetic, flagsChanged, mouseDown, other

    var label: String {
      switch self {
      case .keyDownOn: return "keyDown (bật gõ)"
      case .keyDownOff: return "keyDown (tắt gõ)"
      case .synthetic: return "phím không do người"
      case .flagsChanged: return "flagsChanged"
      case .mouseDown: return "mouseDown"
      case .other: return "khác"
      }
    }

    static func of(_ type: CGEventType, processing: Bool) -> Kind {
      switch type {
      case .keyDown: return processing ? .keyDownOn : .keyDownOff
      case .flagsChanged: return .flagsChanged
      case .leftMouseDown, .rightMouseDown, .otherMouseDown: return .mouseDown
      default: return .other
      }
    }
  }

  /// Trần số mẫu mỗi loại; quá trần thì bỏ mẫu mới (số đếm tổng vẫn tăng).
  let capacity: Int
  private(set) var totalNs: [[UInt32]]
  private(set) var focusNs: [[UInt32]]
  private(set) var axMessages: [[UInt16]]
  private(set) var counts: [Int]
  private(set) var tapDisabled = 0
  private(set) var fieldKindCounts: [String: Int] = [:]
  private(set) var midWordKindChanges = 0
  private(set) var midWordAxisFlips = 0

  init(capacity: Int = 100_000) {
    self.capacity = capacity
    let n = Kind.allCases.count
    totalNs = Array(repeating: [], count: n)
    focusNs = Array(repeating: [], count: n)
    axMessages = Array(repeating: [], count: n)
    counts = Array(repeating: 0, count: n)
    reserve()
  }

  private func reserve() {
    for i in Kind.allCases.indices {
      totalNs[i].reserveCapacity(min(capacity, 4096))
      focusNs[i].reserveCapacity(min(capacity, 4096))
      axMessages[i].reserveCapacity(min(capacity, 4096))
    }
  }

  func record(kind: Kind, totalNs t: UInt64, focusNs f: UInt64, axMessages ax: Int) {
    let i = kind.rawValue
    counts[i] += 1
    guard totalNs[i].count < capacity else { return }
    totalNs[i].append(UInt32(clamping: t))
    focusNs[i].append(UInt32(clamping: f))
    axMessages[i].append(UInt16(clamping: ax))
  }

  func noteTapDisabled() { tapDisabled += 1 }

  func noteFieldKind(_ name: String) { fieldKindCounts[name, default: 0] += 1 }

  /// Một keyDown giữa từ (từ chưa rỗng, cùng app) mà phân loại ô hay trục NFC/NFD đổi.
  func noteMidWord(kindChanged: Bool, axisFlipped: Bool) {
    if kindChanged { midWordKindChanges += 1 }
    if axisFlipped { midWordAxisFlips += 1 }
  }

  func reset() {
    for i in Kind.allCases.indices {
      totalNs[i].removeAll(keepingCapacity: true)
      focusNs[i].removeAll(keepingCapacity: true)
      axMessages[i].removeAll(keepingCapacity: true)
      counts[i] = 0
    }
    tapDisabled = 0
    fieldKindCounts = [:]
    midWordKindChanges = 0
    midWordAxisFlips = 0
  }

  /// Phân vị kiểu "nearest-rank" trên bản đã sắp xếp (p trong 0...100).
  static func percentile<T: BinaryInteger>(_ sorted: [T], _ p: Double) -> T {
    guard !sorted.isEmpty else { return 0 }
    let rank = Int((p / 100 * Double(sorted.count)).rounded(.up))
    return sorted[min(max(rank, 1), sorted.count) - 1]
  }

  private static func us(_ ns: UInt32) -> String {
    String(format: "%.1f", Double(ns) / 1000)
  }

  func summary(header: String = "") -> String {
    var lines: [String] = []
    if !header.isEmpty { lines.append(header) }
    lines.append("thời gian callback (µs) · thời gian chụp focus (µs) · số message AX mỗi event")
    lines.append(
      "loại                 n       p50     p95     p99     max   | focus p50  p95    max   | AX tb   p95  max")
    for kind in Kind.allCases {
      let i = kind.rawValue
      guard counts[i] > 0 else { continue }
      let t = totalNs[i].sorted()
      let f = focusNs[i].sorted()
      let a = axMessages[i].sorted()
      let mean = a.isEmpty ? 0 : Double(a.reduce(0) { $0 + Int($1) }) / Double(a.count)
      lines.append(
        kind.label.padding(toLength: 20, withPad: " ", startingAt: 0)
          + String(format: " %-7d", counts[i])
          + [50.0, 95, 99].map { Self.us(Self.percentile(t, $0)).leftPad(7) }.joined(separator: " ")
          + " " + Self.us(t.last ?? 0).leftPad(7)
          + "   | " + Self.us(Self.percentile(f, 50)).leftPad(9)
          + " " + Self.us(Self.percentile(f, 95)).leftPad(6)
          + " " + Self.us(f.last ?? 0).leftPad(6)
          + "   | " + String(format: "%5.1f", mean)
          + " " + String(Self.percentile(a, 95)).leftPad(5)
          + " " + String(a.last ?? 0).leftPad(4))
    }
    lines.append("tap bị macOS tắt: \(tapDisabled)")
    let kinds = fieldKindCounts.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }
    lines.append("phân loại ô ở keyDown: " + (kinds.isEmpty ? "—" : kinds.joined(separator: ", ")))
    lines.append(
      "giữa từ (cùng app): phân loại ô đổi \(midWordKindChanges), trục NFC/NFD lật \(midWordAxisFlips)")
    return lines.joined(separator: "\n") + "\n"
  }
}

private extension String {
  func leftPad(_ width: Int) -> String {
    count >= width ? self : String(repeating: " ", count: width - count) + self
  }
}

/// Cửa vào của bộ đo cho `EventHook` / `AXHelpers`. Mọi hàm ghi chỉ chạy trên main
/// thread (luồng của event tap); khi tắt chỉ tốn một lần đọc hằng `isEnabled`.
enum HotPathMeter {
  static let defaultsKey = "debug-hot-path-meter"
  static let isEnabled: Bool = UserDefaults.standard.bool(forKey: defaultsKey)
  static let outputPath = "/tmp/vkey-hotpath.txt"
  static let dumpNotification = "dev.longht.vkey.hotpath.dump"
  static let resetNotification = "dev.longht.vkey.hotpath.reset"

  private static var recorder: HotPathRecorder?
  /// Số message AX gửi từ main thread kể từ đầu callback đang đo.
  private static var axMessagesInCallback = 0
  private static var focusNsInCallback: UInt64 = 0
  /// Callback đang đo đã tới khối focus của phím người gõ (`noteKeyDownFocus`). keyDown
  /// không tới đó là phím vkey tự phát / phát lại / bị lọc sớm → loại `synthetic`.
  private static var userKeyDownInCallback = false
  private static var tokens: [Int32] = []
  private static let signposter = OSSignposter(subsystem: "dev.longht.vkey", category: "HotPath")

  /// Gọi một lần lúc mở app, trên main thread.
  static func startIfEnabled() {
    guard isEnabled, recorder == nil else { return }
    recorder = HotPathRecorder()
    var token: Int32 = 0
    if notify_register_dispatch(dumpNotification, &token, .main, { _ in dump() }) == 0 {
      tokens.append(token)
    }
    if notify_register_dispatch(resetNotification, &token, .main, { _ in recorder?.reset() }) == 0 {
      tokens.append(token)
    }
    os_log("HotPathMeter bật — %{public}@", OSLog.default, outputPath)
  }

  static func dump() {
    guard let recorder else { return }
    let text = recorder.summary(
      header: "vkey hot path — \(ISO8601DateFormatter().string(from: Date()))")
    DispatchQueue.global(qos: .utility).async {
      try? text.write(toFile: outputPath, atomically: true, encoding: .utf8)
    }
  }

  @inline(__always) static func now() -> UInt64 { clock_gettime_nsec_np(CLOCK_UPTIME_RAW) }

  /// Bọc trọn một lần callback của tap.
  static func measure(
    type: CGEventType, processing: Bool, _ body: () -> Unmanaged<CGEvent>?
  ) -> Unmanaged<CGEvent>? {
    guard let recorder else { return body() }
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
      recorder.noteTapDisabled()
    }
    axMessagesInCallback = 0
    focusNsInCallback = 0
    userKeyDownInCallback = false
    let state = signposter.beginInterval("tap")
    let start = now()
    let result = body()
    let elapsed = now() &- start
    signposter.endInterval("tap", state)
    let kind: HotPathRecorder.Kind =
      type == .keyDown && !userKeyDownInCallback ? .synthetic : .of(type, processing: processing)
    recorder.record(
      kind: kind, totalNs: elapsed, focusNs: focusNsInCallback, axMessages: axMessagesInCallback)
    return result
  }

  /// Đếm một message AX (một lời gọi `AXUIElementCopy…` / `IsAttributeSettable`).
  /// Chỉ đếm trên main thread: luồng nền (`focusRefresh`, `simulationQueue`) không chẹn tap.
  @inline(__always) static func noteAXMessage() {
    guard isEnabled, pthread_main_np() != 0 else { return }
    axMessagesInCallback &+= 1
  }

  /// Đo đoạn chụp focus (snapshot AX + overlay Smart Switch) trong callback.
  @inline(__always) static func timeFocus<T>(_ body: () -> T) -> T {
    guard isEnabled else { return body() }
    let start = now()
    let result = body()
    focusNsInCallback &+= now() &- start
    return result
  }

  static func noteKeyDownFocus(
    fieldKind: Focused.FieldKind, wordInProgress: Bool, sameApp: Bool,
    kindChanged: Bool, axisFlipped: Bool
  ) {
    guard let recorder else { return }
    userKeyDownInCallback = true
    recorder.noteFieldKind("\(fieldKind)")
    if wordInProgress, sameApp {
      recorder.noteMidWord(kindChanged: kindChanged, axisFlipped: axisFlipped)
    }
  }
}
