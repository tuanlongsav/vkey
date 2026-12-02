//
//  LeftContext.swift
//  VKeyCore
//

import Foundation

/// Ngữ cảnh bên trái cho tự sửa: tối đa 2 từ tiếng Việt vừa xuống bằng Space (cũ → mới,
/// chữ thường, NFC), đúng chữ cuối cùng trên màn hình. Bên gọi xoá khi gặp dấu câu,
/// Enter/Tab, phím di chuyển, ⌫ lùi qua ranh giới từ, phím tắt, click chuột / đổi app.
public struct LeftContext: Equatable {
  public static let maxWords = 2

  public private(set) var words: [String] = []

  public init() {}

  public mutating func removeAll() {
    words.removeAll()
  }

  /// Thêm từ vừa xuống. `nil` (đã trả phím thô), rỗng, hoặc không phải âm tiết của từ
  /// điển tự sửa (`isSyllable`, nhận khoá `nfcDictionaryToken`) thì cắt ngữ cảnh.
  public mutating func push(_ word: String?, isSyllable: (String) -> Bool) {
    guard let word else {
      words.removeAll()
      return
    }
    let token = word.nfcDictionaryToken
    guard !token.isEmpty, isSyllable(token) else {
      words.removeAll()
      return
    }
    words.append(token)
    if words.count > Self.maxWords { words.removeFirst(words.count - Self.maxWords) }
  }
}
