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
    guard let url = resourceURL(name, withExtension: ext) else { return nil }
    return try? String(contentsOf: url, encoding: .utf8)
  }

  /// Nội dung nhị phân của `name.ext` (ánh xạ bộ nhớ khi được); `nil` khi không có tệp.
  static func dataResource(_ name: String, withExtension ext: String) -> Data? {
    guard let url = resourceURL(name, withExtension: ext) else { return nil }
    return try? Data(contentsOf: url, options: .mappedIfSafe)
  }

  /// Đường dẫn của `name.ext` trong bundle; `nil` khi không có tệp.
  static func resourceURL(_ name: String, withExtension ext: String) -> URL? {
    Bundle.main.url(forResource: name, withExtension: ext)
      ?? Bundle.allBundles.compactMap { $0.url(forResource: name, withExtension: ext) }.first
  }
}
