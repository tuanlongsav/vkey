//
//  VietnameseText.swift
//  vkey
//
//  Một chỗ cho các phép chuẩn hoá chuỗi tiếng Việt dùng ở lõi, từ điển và thống kê.
//  Mỗi biến thể giữ ĐÚNG ngữ nghĩa của chỗ gọi cũ (trim hay không, NFC hay không).
//  Codec khoá âm tiết `VietnameseSyllableKey` nằm riêng ở `VietnameseSyllableKey.swift`.
//

import Foundation

public enum VietnameseText {
  /// Mọi chữ thường mang dấu tiếng Việt (gồm `đ`), dạng NFC.
  public static let diacriticCharacters: Set<Character> = Set(
    "àáảãạăắằẳẵặâấầẩẫậ" +
    "èéẻẽẹêếềểễệ" +
    "ìíỉĩị" +
    "òóỏõọôốồổỗộơớờởỡợ" +
    "ùúủũụưứừửữự" +
    "ỳýỷỹỵđ"
  )

  /// Chuỗi có ít nhất một chữ mang dấu tiếng Việt (không phân biệt hoa/thường).
  public static func hasDiacritic(_ word: String) -> Bool {
    if word.utf8.allSatisfy({ $0 < 0x80 }) { return false }
    return word.lowercased().contains { diacriticCharacters.contains($0) }
  }

  /// Dựng `Locale` không rẻ, mà `vietnameseFolded` chạy cho từng từ trong từ điển
  /// mỗi lần gợi ý chính tả — dùng chung một instance.
  fileprivate static let foldingLocale = Locale(identifier: "vi_VN")
}

extension String {
  /// Đường nhanh hạ chữ thường cho chuỗi thuần ASCII (trả `nil` nếu có byte ≥ 0x80);
  /// không cấp phát nếu đã toàn chữ thường.
  private func asciiLowercasedIfASCII() -> String? {
    var needsLower = false
    let bytes = utf8
    for b in bytes {
      if b >= 0x80 { return nil }
      if b >= 0x41 && b <= 0x5A { needsLower = true }
    }
    if !needsLower { return self }
    return String(unsafeUninitializedCapacity: bytes.count) { out in
      var i = 0
      for b in bytes {
        out[i] = (b >= 0x41 && b <= 0x5A) ? (b &+ 0x20) : b
        i += 1
      }
      return i
    }
  }

  /// Trim khoảng trắng + chữ thường, GIỮ dạng Unicode (khoá tra từ điển).
  /// Đường nhanh không cấp phát khi chuỗi đã là ASCII chữ thường không có khoảng trắng hai đầu
  /// (chiếm >95% lượt tra `isEnglishWord` / `isInstantRestoreEnglish` / `lookupEnglish`).
  public var normalizedDictionaryToken: String {
    if isEmpty { return self }
    let bytes = utf8
    let hasEdgeSpace: Bool = {
      guard let first = bytes.first, let last = bytes.last else { return false }
      return first <= 0x20 || last <= 0x20
    }()
    if !hasEdgeSpace, let ascii = asciiLowercasedIfASCII() {
      return ascii
    }
    return trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
  }

  /// `normalizedDictionaryToken` rồi NFC (khoá từ điển tự sửa, mô hình cụm có nghĩa).
  /// Chuỗi thuần ASCII đã tự là NFC nên không cần cầu `precomposedStringWithCanonicalMapping`.
  public var nfcDictionaryToken: String {
    let norm = normalizedDictionaryToken
    if norm.utf8.allSatisfy({ $0 < 0x80 }) { return norm }
    return norm.precomposedStringWithCanonicalMapping
  }

  /// Chữ thường + NFC, KHÔNG trim (so khớp ứng viên tự sửa).
  /// Đường nhanh không cấp phát khi chuỗi là ASCII chữ thường.
  public var nfcLowercased: String {
    if isEmpty { return self }
    if let ascii = asciiLowercasedIfASCII() { return ascii }
    return lowercased().precomposedStringWithCanonicalMapping
  }

  /// Gập dấu + hoa/thường (`đ` → `d`) để so khớp mờ tiếng Việt.
  /// Đường nhanh thuần Swift cho âm tiết chữ cái Việt/ASCII (nhanh hơn ~30× so với
  /// `NSString.folding` theo `Locale(vi_VN)`), rơi về Foundation khi gặp ký tự khác.
  public var vietnameseFolded: String {
    if let fast = VietnameseSyllableKey.foldedASCII(self) {
      return fast
    }
    let prepared = replacingOccurrences(of: "đ", with: "d")
      .replacingOccurrences(of: "Đ", with: "d")
    return prepared.folding(
      options: [.diacriticInsensitive, .caseInsensitive],
      locale: VietnameseText.foldingLocale
    )
  }

  /// True if the string consists solely of ASCII letters (a–z, A–Z).
  public var isASCIIAlphabeticWord: Bool {
    guard !isEmpty else { return false }
    return utf8.allSatisfy { ($0 >= 0x41 && $0 <= 0x5A) || ($0 >= 0x61 && $0 <= 0x7A) }
  }
}
