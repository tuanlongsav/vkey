//
//  StartupTrace.swift
//  vkey
//
//  Mốc khởi động (GĐ6): mỗi bước nạp từ điển ghi một khoảng `OSSignposter` và một dòng log
//  "<bước> xong: <thời gian> ms, +<ms> từ lúc mở tiến trình". Chỉ ghi, không đổi hành vi.
//  Xem bằng:
//
//      log stream --level info --predicate 'subsystem == "dev.longht.vkey" AND category == "startup"'
//
//  hoặc Instruments (Points of Interest / os_signpost). Chi tiết ở `Tools/probe/README.md`, mục "GĐ6".
//

import Darwin
import Foundation
import os

enum StartupTrace {
  private static let logger = Logger(subsystem: "dev.longht.vkey", category: "startup")
  private static let signposter = OSSignposter(subsystem: "dev.longht.vkey", category: "startup")

  /// Lúc tiến trình bắt đầu (kernel `p_starttime`), để tính mốc "+ms từ lúc mở".
  private static let processStart: Date? = {
    var info = kinfo_proc()
    var size = MemoryLayout<kinfo_proc>.stride
    var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
    guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0 else { return nil }
    let tv = info.kp_proc.p_un.__p_starttime
    return Date(timeIntervalSince1970: TimeInterval(tv.tv_sec) + TimeInterval(tv.tv_usec) / 1e6)
  }()

  struct Token {
    fileprivate let name: StaticString
    fileprivate let state: OSSignpostIntervalState
    fileprivate let startNanos: UInt64
  }

  static func begin(_ name: StaticString) -> Token {
    _ = processStart
    return Token(
      name: name,
      state: signposter.beginInterval(name),
      startNanos: DispatchTime.now().uptimeNanoseconds)
  }

  static func end(_ token: Token) {
    signposter.endInterval(token.name, token.state)
    let ms = Double(DispatchTime.now().uptimeNanoseconds - token.startNanos) / 1e6
    let sinceLaunch = processStart.map { Date().timeIntervalSince($0) * 1000 } ?? -1
    let name = String(describing: token.name)
    logger.notice(
      "\(name, privacy: .public) xong: \(ms, format: .fixed(precision: 1)) ms, +\(sinceLaunch, format: .fixed(precision: 0)) ms từ lúc mở")
  }

  @discardableResult
  static func measure<T>(_ name: StaticString, _ body: () throws -> T) rethrows -> T {
    let token = begin(name)
    defer { end(token) }
    return try body()
  }
}
