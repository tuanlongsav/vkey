//
//  TypingEnvironment.swift
//  vkey
//
//  Mọi thứ `WordBuffer` cần từ bên ngoài cho một phím: tuỳ chọn engine và hai
//  câu hỏi từ điển. `App/` dựng một lần mỗi lời gọi `push`/`pop` (xem
//  `App/InputSettingsBridge.swift`), nên `Input/` không tự đọc cài đặt hay từ điển
//  dùng chung.
//

import Foundation

struct TypingEnvironment {
  var options: EngineOptions
  /// Chuỗi phím (chữ thường) là một từ tiếng Anh cần trả phím thô ngay khi gõ.
  var isInstantRestoreEnglish: (String) -> Bool
  /// Chuỗi đã biến đổi là một từ tiếng Việt có trong từ điển.
  var isVietnameseWord: (String) -> Bool
}
