//
//  TypoCorrectionExceptions.swift
//  vkey
//

import Defaults
import Foundation

/// Danh sách "Chữ không tự sửa" (Defaults `typo-correction-exceptions`): phím thô của các
/// chữ người gõ đã ⌫ hoàn tác sau khi bị tự sửa.
enum TypoCorrectionExceptions {
  static let maxCount = 500

  /// Danh sách chữ đã hoàn tác (Set, dựng lại khi Defaults đổi).
  private static let cache = DefaultsDerivedCache<Set<String>>(.typoCorrectionExceptions) {
    Set(Defaults[.typoCorrectionExceptions].map { $0.lowercased() })
  }

  static var current: Set<String> { cache.value }

  /// Thêm `raw` vào danh sách chữ không tự sửa (giữ ≤ 500, mới nhất cuối).
  static func remember(_ raw: String) {
    let key = raw.lowercased()
    guard !key.isEmpty else { return }
    var list = Defaults[.typoCorrectionExceptions].filter { $0.lowercased() != key }
    list.append(key)
    if list.count > maxCount {
      list.removeFirst(list.count - maxCount)
    }
    Defaults[.typoCorrectionExceptions] = list
  }
}
