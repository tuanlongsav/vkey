//
//  TypingEnvironment.swift
//  vkey
//
//  Mọi thứ `WordBuffer` cần từ bên ngoài cho một phím: tuỳ chọn engine, các câu
//  hỏi từ điển và chính sách "Từ lạ". `App/` dựng một lần mỗi lời gọi `push`/`pop`
//  (xem `App/InputSettingsBridge.swift`), nên `Input/` không tự đọc cài đặt hay từ
//  điển dùng chung.
//

import Foundation

struct TypingEnvironment {
  var options: EngineOptions
  /// Chuỗi phím (chữ thường) là một từ tiếng Anh cần trả phím thô ngay khi gõ.
  var isInstantRestoreEnglish: (String) -> Bool
  /// Chuỗi đã biến đổi là một từ tiếng Việt có trong từ điển.
  var isVietnameseWord: (String) -> Bool
  /// Chuỗi đã biến đổi là một âm tiết tiếng Việt thật (theo khoá chuẩn, gồm từ điển
  /// cá nhân khi bật). Mặc định `true` = không có từ lạ.
  var isRealSyllable: (String) -> Bool = { _ in true }
  /// Chuỗi đang gõ dở còn đường tới một âm tiết thật. Mặc định `true`.
  var canReachSyllable: (String) -> Bool = { _ in true }
  /// Cách xử lý từ lạ (cài đặt `unknownSyllablePolicy`).
  var unknownSyllablePolicy: UnknownSyllablePolicy = .restoreRaw
  /// Công tắc "Cho phép âm tiết ngoài từ điển" (khoá lưu `freeMarkModeEnabled`):
  /// bật thì không có từ lạ ở mọi chế độ.
  var allowsOutOfDictionarySyllables: Bool = false
}
