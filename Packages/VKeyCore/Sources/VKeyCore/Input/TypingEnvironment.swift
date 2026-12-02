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

public struct TypingEnvironment {
  public var options: EngineOptions
  /// Chuỗi phím (chữ thường) là một từ tiếng Anh cần trả phím thô ngay khi gõ.
  public var isInstantRestoreEnglish: (String) -> Bool
  /// Chuỗi đã biến đổi là một từ tiếng Việt có trong từ điển.
  public var isVietnameseWord: (String) -> Bool
  /// Chuỗi đã biến đổi là một âm tiết tiếng Việt thật (theo khoá chuẩn, gồm từ điển
  /// cá nhân khi bật). Mặc định `true` = không có từ lạ.
  public var isRealSyllable: (String) -> Bool = { _ in true }
  /// Chuỗi đang gõ dở còn đường tới một âm tiết thật. Mặc định `true`.
  public var canReachSyllable: (String) -> Bool = { _ in true }
  /// Cách xử lý từ lạ (cài đặt `unknownSyllablePolicy`).
  public var unknownSyllablePolicy: UnknownSyllablePolicy = .restoreRaw
  /// Công tắc "Cho phép âm tiết ngoài từ điển" (khoá lưu `freeMarkModeEnabled`):
  /// bật thì không có từ lạ ở mọi chế độ.
  public var allowsOutOfDictionarySyllables: Bool = false

  public init(
    options: EngineOptions,
    isInstantRestoreEnglish: @escaping (String) -> Bool,
    isVietnameseWord: @escaping (String) -> Bool,
    isRealSyllable: @escaping (String) -> Bool = { _ in true },
    canReachSyllable: @escaping (String) -> Bool = { _ in true },
    unknownSyllablePolicy: UnknownSyllablePolicy = .restoreRaw,
    allowsOutOfDictionarySyllables: Bool = false
  ) {
    self.options = options
    self.isInstantRestoreEnglish = isInstantRestoreEnglish
    self.isVietnameseWord = isVietnameseWord
    self.isRealSyllable = isRealSyllable
    self.canReachSyllable = canReachSyllable
    self.unknownSyllablePolicy = unknownSyllablePolicy
    self.allowsOutOfDictionarySyllables = allowsOutOfDictionarySyllables
  }
}
