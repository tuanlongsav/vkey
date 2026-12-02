//
//  Bundle+TextResource.swift
//  vkey
//
//  Đọc một tệp văn bản UTF-8 trong bundle. Tìm ở `Bundle.main` trước, rồi mọi bundle
//  đã nạp (bundle test chạy trong host app vẫn tìm thấy tài nguyên).
//

import Foundation

extension Bundle {
  /// Nội dung UTF-8 của `name.ext`; `nil` khi không có tệp hoặc không đọc được.
  static func textResource(_ name: String, withExtension ext: String) -> String? {
    let url = Bundle.main.url(forResource: name, withExtension: ext)
      ?? Bundle.allBundles.compactMap { $0.url(forResource: name, withExtension: ext) }.first
    guard let url else { return nil }
    return try? String(contentsOf: url, encoding: .utf8)
  }
}
