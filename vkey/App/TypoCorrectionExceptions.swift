//
//  TypoCorrectionExceptions.swift
//  vkey
//

import Defaults
import Foundation

/// Danh sách "Chữ không tự sửa" (Defaults `typo-correction-exceptions`): phím thô của các
/// chữ người gõ đã ⌫ hoàn tác HAI lần sau khi bị tự sửa. Lần hoàn tác đầu chỉ ghi vào
/// `typo-undo-once`: ⌫ ngay sau Space rất hay là để xoá dấu cách (thêm dấu phẩy, sửa chữ
/// khác), không phải từ chối lần sửa — nhớ ngay thì lỗi gõ như `suuwar` bị cấm sửa mãi. Và
/// chỉ tính khi chữ thô vừa khôi phục được chốt nguyên vẹn (`InputProcessor`, GĐ10): ⌫ tiếp
/// để xoá cả chữ gõ lại thì không ghi gì.
enum TypoCorrectionExceptions {
  static let maxCount = 500
  static let maxUndoOnceCount = 200

  /// Danh sách chữ đã hoàn tác (Set, dựng lại khi Defaults đổi).
  private static let cache = DefaultsDerivedCache<Set<String>>(.typoCorrectionExceptions) {
    Set(Defaults[.typoCorrectionExceptions].map { $0.lowercased() })
  }

  static var current: Set<String> { cache.value }

  /// ⌫ hoàn tác một lần tự sửa của `raw`: lần đầu chỉ ghi nhớ tạm, lần thứ hai (kể cả sau khi
  /// khởi động lại) mới thêm vào "Chữ không tự sửa". Từ đang gõ vẫn không bị sửa lại ngay
  /// (`TypoUndoTracker.suppressed`, bên gọi lo).
  static func recordUndo(_ raw: String) {
    let key = raw.lowercased()
    guard !key.isEmpty else { return }
    var once = Defaults[.typoUndoOnce]
    if once.contains(key) {
      once.removeAll { $0 == key }
      Defaults[.typoUndoOnce] = once
      remember(key)
      return
    }
    once.append(key)
    if once.count > maxUndoOnceCount {
      once.removeFirst(once.count - maxUndoOnceCount)
    }
    Defaults[.typoUndoOnce] = once
  }

  /// Thêm `raw` vào danh sách chữ không tự sửa (giữ ≤ 500, mới nhất cuối) và dọn bản ghi
  /// tạm trong `typo-undo-once` nếu có.
  static func remember(_ raw: String) {
    let key = raw.lowercased()
    guard !key.isEmpty else { return }
    let once = Defaults[.typoUndoOnce]
    if once.contains(where: { $0.lowercased() == key }) {
      Defaults[.typoUndoOnce] = once.filter { $0.lowercased() != key }
    }
    var list = Defaults[.typoCorrectionExceptions].filter { $0.lowercased() != key }
    list.append(key)
    if list.count > maxCount {
      list.removeFirst(list.count - maxCount)
    }
    Defaults[.typoCorrectionExceptions] = list
  }

  /// 6.4, chạy một lần: trước đây một lần ⌫ đã đủ vào danh sách. Mục cũ là lỗi lặp phím
  /// không ai gõ chủ ý (`looksLikeKeyRepeatTypo`) thì chuyển sang `typo-undo-once` (hoàn tác
  /// lần nữa thì vào lại); mục khác — có thể do bấm "Không sửa nữa" — giữ nguyên.
  static func migrateToUndoOnce() {
    guard !Defaults[.didMigrateTypoUndoOnce] else { return }
    Defaults[.didMigrateTypoUndoOnce] = true
    let list = Defaults[.typoCorrectionExceptions]
    let moved = list.map { $0.lowercased() }.filter(looksLikeKeyRepeatTypo)
    guard !moved.isEmpty else { return }
    var once = Defaults[.typoUndoOnce]
    for key in moved where !once.contains(key) { once.append(key) }
    if once.count > maxUndoOnceCount { once.removeFirst(once.count - maxUndoOnceCount) }
    Defaults[.typoUndoOnce] = once
    let movedSet = Set(moved)
    Defaults[.typoCorrectionExceptions] = list.filter { !movedSet.contains($0.lowercased()) }
  }

  /// Chuỗi phím có chữ lặp mà cả Telex lẫn VNI không bao giờ cần: ba chữ giống nhau liền
  /// nhau (`caaau`, `duuuwj`), hoặc hai chữ giống nhau khác `a e o d` (`suuwar`, `khuung`).
  static func looksLikeKeyRepeatTypo(_ raw: String) -> Bool {
    let chars = Array(raw.lowercased())
    var i = 0
    while i < chars.count {
      var j = i + 1
      while j < chars.count, chars[j] == chars[i] { j += 1 }
      let run = j - i
      if chars[i].isLetter, run >= 3 || (run == 2 && !"aeod".contains(chars[i])) { return true }
      i = j
    }
    return false
  }
}
