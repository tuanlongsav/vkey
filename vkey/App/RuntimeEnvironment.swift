//
//  RuntimeEnvironment.swift
//  vkey
//
//  Một chỗ duy nhất trả lời "đang chạy dưới XCTest không?" — để test không chạm
//  máy thật (phát phím vào app đang mở, ghi thống kê vào thư mục người dùng,
//  nạp từ điển nền bất đồng bộ).
//

import Foundation

enum RuntimeEnvironment {
  /// `true` khi tiến trình là host của XCTest (Xcode đặt `XCTestConfigurationFilePath`).
  static let isRunningTests: Bool =
    ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

  /// Thư mục tạm riêng cho tiến trình test (thay `~/Library/Application Support/vkey/…`).
  static func testScratchDirectory(_ name: String) -> URL {
    FileManager.default.temporaryDirectory
      .appendingPathComponent(
        "vkey-tests-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)
      .appendingPathComponent(name, isDirectory: true)
  }
}
