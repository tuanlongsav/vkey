//
//  VietnameseText.swift
//  vkey
//
//  Một chỗ cho các phép chuẩn hoá chuỗi tiếng Việt dùng ở lõi, từ điển và thống kê.
//  Mỗi biến thể giữ ĐÚNG ngữ nghĩa của chỗ gọi cũ (trim hay không, NFC hay không).
//

import Foundation

enum VietnameseText {
  /// Mọi chữ thường mang dấu tiếng Việt (gồm `đ`), dạng NFC.
  static let diacriticCharacters: Set<Character> = Set(
    "àáảãạăắằẳẵặâấầẩẫậ" +
    "èéẻẽẹêếềểễệ" +
    "ìíỉĩị" +
    "òóỏõọôốồổỗộơớờởỡợ" +
    "ùúủũụưứừửữự" +
    "ỳýỷỹỵđ"
  )

  /// Chuỗi có ít nhất một chữ mang dấu tiếng Việt (không phân biệt hoa/thường).
  static func hasDiacritic(_ word: String) -> Bool {
    word.lowercased().contains { diacriticCharacters.contains($0) }
  }

  /// Dựng `Locale` không rẻ, mà `vietnameseFolded` chạy cho từng từ trong từ điển
  /// mỗi lần gợi ý chính tả — dùng chung một instance.
  fileprivate static let foldingLocale = Locale(identifier: "vi_VN")
}

extension String {
  /// Trim khoảng trắng + chữ thường, GIỮ dạng Unicode (khoá tra từ điển).
  var normalizedDictionaryToken: String {
    trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
  }

  /// `normalizedDictionaryToken` rồi NFC (khoá từ điển tự sửa, mô hình cụm có nghĩa).
  var nfcDictionaryToken: String {
    normalizedDictionaryToken.precomposedStringWithCanonicalMapping
  }

  /// Chữ thường + NFC, KHÔNG trim (so khớp ứng viên tự sửa).
  var nfcLowercased: String {
    lowercased().precomposedStringWithCanonicalMapping
  }

  /// Gập dấu + hoa/thường (`đ` → `d`) để so khớp mờ tiếng Việt.
  var vietnameseFolded: String {
    let prepared = replacingOccurrences(of: "đ", with: "d")
      .replacingOccurrences(of: "Đ", with: "d")
    return prepared.folding(
      options: [.diacriticInsensitive, .caseInsensitive],
      locale: VietnameseText.foldingLocale
    )
  }

  /// True if the string consists solely of ASCII letters (a–z, A–Z).
  var isASCIIAlphabeticWord: Bool {
    guard !isEmpty else { return false }
    return unicodeScalars.allSatisfy {
      let value = $0.value
      return (value >= 65 && value <= 90) || (value >= 97 && value <= 122)
    }
  }
}
