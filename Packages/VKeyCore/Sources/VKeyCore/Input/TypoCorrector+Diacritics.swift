//
//  TypoCorrector+Diacritics.swift
//  VKeyCore
//
//  Tiện ích dấu tiếng Việt dùng khi xếp hạng tự sửa (`toneMark`, `changesTypedTone`,
//  `markSignature`, `addsOnlyMarks`, `isDominatedBase`). Đường nhanh thuần Swift qua
//  `VietnameseSyllableKey` để tránh cầu `NSString.decomposedStringWithCanonicalMapping`.
//

import Foundation

extension TypoCorrector {
  /// `word` mang thanh khác với thanh đã có trong chữ gõ ra `original` (`nil` / thanh ngang: không).
  static func changesTypedTone(_ word: String, original: String?) -> Bool {
    guard let original, let typed = toneMark(of: original) else { return false }
    return toneMark(of: word) != typed
  }

  /// Dấu thanh (dấu kết hợp Unicode) của một âm tiết, `nil` khi thanh ngang.
  static func toneMark(of word: String) -> Unicode.Scalar? {
    if word.utf8.allSatisfy({ $0 < 0x80 }) { return nil }
    if let (_, tone) = VietnameseSyllableKey.decodeToArray(word) {
      return toneScalar(for: tone)
    }
    for scalar in word.decomposedStringWithCanonicalMapping.unicodeScalars {
      switch scalar.value {
      case 0x0300, 0x0301, 0x0303, 0x0309, 0x0323: return scalar
      default: break
      }
    }
    return nil
  }

  /// Dấu thanh + dấu mũ / móc / trăng (dấu kết hợp NFD, đã sắp) và số chữ `đ` của `word`.
  static func markSignature(_ word: String) -> [UInt32] {
    if word.utf8.allSatisfy({ $0 < 0x80 }) { return [] }
    if let (letters, tone) = VietnameseSyllableKey.decodeToArray(word) {
      var out: [UInt32] = []
      out.reserveCapacity(4)
      for b in letters {
        switch b {
        case UInt8(ascii: "A"), UInt8(ascii: "E"), UInt8(ascii: "O"): out.append(0x0302)
        case UInt8(ascii: "B"): out.append(0x0306)
        case UInt8(ascii: "P"), UInt8(ascii: "U"): out.append(0x031B)
        case UInt8(ascii: "D"): out.append(0x0111)
        default: break
        }
      }
      if let scalar = toneScalar(for: tone) {
        out.append(scalar.value)
      }
      if out.count > 1 { out.sort() }
      return out
    }
    var out: [UInt32] = []
    for scalar in word.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars {
      switch scalar.value {
      case 0x0300, 0x0301, 0x0303, 0x0309, 0x0323, 0x0302, 0x0306, 0x031B, 0x0111:
        out.append(scalar.value)
      default: break
      }
    }
    return out.sorted()
  }

  /// `base` chỉ là nửa đầu của cách sửa `top`: `base` bỏ phím lặp (hay nửa cặp dấu mũ) mà
  /// không thành cụm, không mở cụm với các từ trước; `top` là đúng chữ đó THÊM dấu (cùng chữ
  /// khi bỏ dấu, giữ mọi dấu của `base`) và có bằng chứng ngữ cảnh (khớp cụm từ điển, kết hợp
  /// quen trên Wikipedia mà `base` không có: `tôi` + `khongg` → "không", hoặc cụm cá nhân quen
  /// `personalCollocation` mà `base` chưa có bằng chứng). Vd `lịch` + `ssuw`: "sư" (bỏ s
  /// lặp) so với "sử" (bỏ s lặp + quên phím hỏi, "lịch sử"). Phím lặp chắc chắn là lỗi, câu
  /// hỏi chỉ là có thêm một lỗi quên dấu nữa không, và cụm trả lời câu đó, nên `base` không
  /// phải đối thủ của `top`. Đổi dấu người gõ đã gõ ("mắt" → "mặt") thì không thuộc loại này.
  static func isDominatedBase(_ base: Candidate, by top: Candidate) -> Bool {
    guard top.context >= .bigram
            || (top.corpusCollocation && !base.corpusCollocation)
            || (top.personalCollocation && !base.hasContextEvidence),
          base.context == .none, !base.opensPhrase,
          base.edit.isHalfFix
    else { return false }
    return addsOnlyMarks(top.word, to: base.word)
  }

  /// `top` là đúng chữ `base` THÊM dấu: cùng chữ khi bỏ dấu, giữ mọi dấu của `base`, nhiều dấu
  /// hơn ("noi" → "nói", "sư" → "sử"; không phải "mắt" → "mặt").
  static func addsOnlyMarks(_ top: String, to base: String) -> Bool {
    guard base != top, base.vietnameseFolded == top.vietnameseFolded else { return false }
    let baseMarks = markSignature(base)
    var topMarks = markSignature(top)
    guard topMarks.count > baseMarks.count else { return false }
    for mark in baseMarks {
      guard let i = topMarks.firstIndex(of: mark) else { return false }
      topMarks.remove(at: i)
    }
    return true
  }

  private static func toneScalar(for tone: UInt8) -> Unicode.Scalar? {
    switch tone {
    case 1: return Unicode.Scalar(0x0301)  // sắc
    case 2: return Unicode.Scalar(0x0300)  // huyền
    case 3: return Unicode.Scalar(0x0309)  // hỏi
    case 4: return Unicode.Scalar(0x0303)  // ngã
    case 5: return Unicode.Scalar(0x0323)  // nặng
    default: return nil
    }
  }
}
