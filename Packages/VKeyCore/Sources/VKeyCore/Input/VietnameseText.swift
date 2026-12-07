//
//  VietnameseText.swift
//  vkey
//
//  Một chỗ cho các phép chuẩn hoá chuỗi tiếng Việt dùng ở lõi, từ điển và thống kê.
//  Mỗi biến thể giữ ĐÚNG ngữ nghĩa của chỗ gọi cũ (trim hay không, NFC hay không).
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
  /// Trim khoảng trắng + chữ thường, GIỮ dạng Unicode (khoá tra từ điển).
  /// Đường nhanh không cấp phát khi chuỗi đã là ASCII chữ thường không có khoảng trắng hai đầu
  /// (chiếm >95% lượt tra `isEnglishWord` / `isInstantRestoreEnglish` / `lookupEnglish`).
  public var normalizedDictionaryToken: String {
    if isEmpty { return self }
    var isASCII = true
    var needsLower = false
    var hasEdgeSpace = false
    let bytes = utf8
    if let first = bytes.first, let last = bytes.last, first <= 0x20 || last <= 0x20 {
      hasEdgeSpace = true
    }
    if !hasEdgeSpace {
      for b in bytes {
        if b >= 0x80 {
          isASCII = false
          break
        }
        if b >= 0x41 && b <= 0x5A {
          needsLower = true
        }
      }
      if isASCII {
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
    var isASCII = true
    var needsLower = false
    let bytes = utf8
    for b in bytes {
      if b >= 0x80 {
        isASCII = false
        break
      }
      if b >= 0x41 && b <= 0x5A {
        needsLower = true
      }
    }
    if isASCII {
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

// MARK: - Khoá chuẩn âm tiết (không phân biệt dấu cũ/mới, NFC/NFD, hoa/thường)

/// Mã hoá một âm tiết tiếng Việt thành khoá ASCII chuẩn dùng chung giữa `VKeyCore`
/// (`PersonalUsage`, `TypoCorrector`) và lớp từ điển (`SyllableIndex`, `AutocorrectDictionary`,
/// `LexiconManager`).
///
/// Mã hoá (thường ≤ 15 byte nên Swift giữ nội tuyến, không cấp phát heap):
///   - mỗi chữ cái một byte: `a`…`z` cho chữ trơn; chữ mang dấu phụ viết HOA:
///     `A`=â, `B`=ă, `E`=ê, `O`=ô, `P`=ơ, `U`=ư, `D`=đ;
///   - cuối cùng một chữ số thanh: `0` ngang, `1` sắc, `2` huyền, `3` hỏi, `4` ngã, `5` nặng.
/// Ví dụ: `khoẻ`, `khỏe`, `KHOẺ` → `khoe3`; `người` → `ngUPi2`; `đa` → `Da0`.
public enum VietnameseSyllableKey {
  /// Khoá chuẩn, `nil` nếu `syllable` không phải một âm tiết chữ cái (rỗng, có
  /// chữ số/khoảng trắng/dấu câu, chữ ngoài bảng tiếng Việt, hai dấu thanh…).
  public static func canonicalKey(_ syllable: String) -> String? {
    canonicalKey(syllable[...])
  }

  /// Overload nhận `Substring` (tránh cấp phát `String` trung gian khi phân tích tệp từ điển).
  public static func canonicalKey(_ syllable: Substring) -> String? {
    var ok = false
    let key = String(unsafeUninitializedCapacity: syllable.utf8.count + 1) { out in
      guard let (count, tone) = decode(syllable, into: out), count < out.count else { return 0 }
      out[count] = 0x30 &+ tone
      ok = true
      return count + 1
    }
    return ok ? key : nil
  }

  /// Gập dấu + chữ thường thuần ASCII cho chuỗi chỉ gồm chữ cái tiếng Việt/ASCII
  /// (cả NFC lẫn NFD); trả `nil` nếu có ký tự ngoài bảng chữ cái Việt (khoảng trắng, chữ số,
  /// dấu câu, chữ châu Âu khác…) để caller rơi về `Foundation.folding`.
  public static func foldedASCII(_ s: String) -> String? {
    if s.isEmpty { return "" }
    var ok = false
    let out = String(unsafeUninitializedCapacity: s.utf8.count) { buf in
      guard let (count, _) = decode(s[...], into: buf) else { return 0 }
      for i in 0..<count {
        buf[i] = baseLetter(buf[i])
      }
      ok = true
      return count
    }
    return ok ? out : nil
  }

  /// Khoá tra cứu cho một từ/âm tiết: ưu tiên `canonicalKey`, rơi về `"\0" + nfcDictionaryToken`
  /// nếu chuỗi chứa ký tự ngoài bảng âm tiết (vd dấu gạch ngang hoặc chữ số VNI `tin1` — phải
  /// tách khỏi không gian khoá `canonicalKey` vốn kết thúc bằng chữ số thanh `0…5` như `"tin1"` = `"tín"`).
  public static func lookupKey(_ syllable: String) -> String {
    lookupKey(syllable[...])
  }

  /// Overload nhận `Substring` (không đi qua cầu `NSString.trimmingCharacters` ở đường nóng).
  public static func lookupKey(_ syllable: Substring) -> String {
    let trimmed = trimWhitespace(syllable)
    guard !trimmed.isEmpty else { return "" }
    if let canonical = canonicalKey(trimmed) { return canonical }
    return "\u{0}" + String(trimmed).nfcDictionaryToken
  }

  /// Khoá tra cứu cho cụm âm tiết (nối bằng dấu cách, không phân biệt kiểu dấu cũ/mới).
  /// Ghép thẳng vào một `String` thay vì cấp phát mảng `[String]` trung gian; cụm 2 âm tiết
  /// không gọi `reserveCapacity` để giữ nguyên chuỗi nhỏ nội tuyến (SSO ≤ 15 byte, không malloc).
  public static func phraseLookupKey(_ words: [String]) -> String {
    guard !words.isEmpty else { return "" }
    if words.count == 1 { return lookupKey(words[0]) }
    if words.count == 2 {
      var out = lookupKey(words[0])
      out.append(" ")
      out.append(lookupKey(words[1]))
      return out
    }
    var out = ""
    out.reserveCapacity(words.count * 8)
    for (index, word) in words.enumerated() {
      if index > 0 { out.append(" ") }
      out.append(lookupKey(word))
    }
    return out
  }

  /// Khoá tra cứu cho chuỗi cụm cách nhau bởi dấu cách.
  public static func phraseLookupKey(from phrase: String) -> String {
    var out = ""
    if phrase.utf8.count > 15 {
      out.reserveCapacity(phrase.utf8.count + 4)
    }
    var first = true
    for part in phrase.split(separator: " ") {
      let key = lookupKey(part)
      guard !key.isEmpty else { continue }
      if !first { out.append(" ") }
      first = false
      out.append(key)
    }
    return out
  }

  public static func decodeToArray(_ syllable: String) -> ([UInt8], UInt8)? {
    decodeToArray(syllable[...])
  }

  public static func decodeToArray(_ syllable: Substring) -> ([UInt8], UInt8)? {
    var buffer = [UInt8](repeating: 0, count: syllable.utf8.count)
    let result = buffer.withUnsafeMutableBufferPointer { decode(syllable, into: $0) }
    guard let (count, tone) = result else { return nil }
    buffer.removeSubrange(count...)
    return (buffer, tone)
  }

  public static func key(_ letters: ArraySlice<UInt8>, tone: UInt8) -> String {
    String(unsafeUninitializedCapacity: letters.count + 1) { out in
      var i = 0
      for b in letters {
        out[i] = b
        i += 1
      }
      out[i] = 0x30 &+ tone
      return i + 1
    }
  }

  /// Xây khoá trực tiếp từ bộ đệm byte tái sử dụng (không cấp phát mảng trung gian trong vòng lặp `SyllableIndex`).
  public static func key(bytes: [UInt8], count: Int, tone: UInt8) -> String {
    let n = max(0, min(count, bytes.count))
    return String(unsafeUninitializedCapacity: n + 1) { out in
      for i in 0..<n { out[i] = bytes[i] }
      out[n] = 0x30 &+ tone
      return n + 1
    }
  }

  private static func trimWhitespace(_ s: Substring) -> Substring {
    guard !s.isEmpty else { return s }
    // Đường nhanh: không có khoảng trắng ở hai đầu (99.9% từ khi gõ hoặc sau `split`).
    if let first = s.unicodeScalars.first, let last = s.unicodeScalars.last,
       !first.properties.isWhitespace, !last.properties.isWhitespace {
      return s
    }
    var start = s.startIndex
    var end = s.endIndex
    while start < end, s[start].unicodeScalars.allSatisfy(\.properties.isWhitespace) {
      start = s.index(after: start)
    }
    while end > start {
      let prev = s.index(before: end)
      if s[prev].unicodeScalars.allSatisfy(\.properties.isWhitespace) {
        end = prev
      } else {
        break
      }
    }
    return s[start..<end]
  }

  /// Chữ mang mũ/móc/trăng/đ được mã hoá HOA.
  public static func isModified(_ letter: UInt8) -> Bool {
    letter >= UInt8(ascii: "A") && letter <= UInt8(ascii: "Z")
  }

  public static func baseLetter(_ letter: UInt8) -> UInt8 {
    switch letter {
    case UInt8(ascii: "A"), UInt8(ascii: "B"): return UInt8(ascii: "a")
    case UInt8(ascii: "E"): return UInt8(ascii: "e")
    case UInt8(ascii: "O"), UInt8(ascii: "P"): return UInt8(ascii: "o")
    case UInt8(ascii: "U"): return UInt8(ascii: "u")
    case UInt8(ascii: "D"): return UInt8(ascii: "d")
    default: return letter
    }
  }

  public static func isVowel(_ letter: UInt8) -> Bool {
    switch baseLetter(letter) {
    case UInt8(ascii: "a"), UInt8(ascii: "e"), UInt8(ascii: "i"),
      UInt8(ascii: "o"), UInt8(ascii: "u"), UInt8(ascii: "y"):
      return true
    default:
      return false
    }
  }

  // MARK: - Giải mã chữ

  /// Ghi các chữ (đã gắn mũ/móc/trăng/đ) vào `out`, trả số chữ và thanh.
  /// `nil` nếu không phải âm tiết chữ cái. Nhận cả NFC lẫn NFD.
  private static func decode(
    _ s: Substring, into out: UnsafeMutableBufferPointer<UInt8>
  ) -> (count: Int, tone: UInt8)? {
    var count = 0
    var tone: UInt8 = 0
    for scalar in s.unicodeScalars {
      let value = scalar.value
      if value < 0x80 {
        let byte: UInt8
        if value >= 0x61, value <= 0x7A {
          byte = UInt8(value)
        } else if value >= 0x41, value <= 0x5A {
          byte = UInt8(value + 0x20)
        } else {
          return nil
        }
        guard count < out.count else { return nil }
        out[count] = byte
        count += 1
      } else if let mark = combiningTone(value) {
        guard count > 0, tone == 0 else { return nil }
        tone = mark
      } else if value == 0x0302 || value == 0x0306 || value == 0x031B {
        guard count > 0, let modified = applyModifier(value, to: out[count - 1]) else { return nil }
        out[count - 1] = modified
      } else if value >= tableStart, value < tableEnd {
        let entry = precomposedTable[Int(value - tableStart)]
        guard entry != 0, count < out.count else { return nil }
        let entryTone = UInt8(truncatingIfNeeded: entry >> 8)
        if entryTone != 0 {
          guard tone == 0 else { return nil }
          tone = entryTone
        }
        out[count] = UInt8(truncatingIfNeeded: entry)
        count += 1
      } else {
        return nil
      }
    }
    return count > 0 ? (count, tone) : nil
  }

  private static func combiningTone(_ value: UInt32) -> UInt8? {
    switch value {
    case 0x0301, 0x0341: return 1  // sắc
    case 0x0300, 0x0340: return 2  // huyền
    case 0x0309: return 3  // hỏi
    case 0x0303: return 4  // ngã
    case 0x0323: return 5  // nặng
    default: return nil
    }
  }

  private static func applyModifier(_ value: UInt32, to letter: UInt8) -> UInt8? {
    switch (value, letter) {
    case (0x0302, UInt8(ascii: "a")): return UInt8(ascii: "A")
    case (0x0302, UInt8(ascii: "e")): return UInt8(ascii: "E")
    case (0x0302, UInt8(ascii: "o")): return UInt8(ascii: "O")
    case (0x0306, UInt8(ascii: "a")): return UInt8(ascii: "B")
    case (0x031B, UInt8(ascii: "o")): return UInt8(ascii: "P")
    case (0x031B, UInt8(ascii: "u")): return UInt8(ascii: "U")
    default: return nil
    }
  }

  // MARK: - Bảng chữ dựng sẵn

  private static let tableStart: UInt32 = 0x00C0
  private static let tableEnd: UInt32 = 0x1EFA  // sau `ỹ` U+1EF9

  private static let precomposedTable: [UInt16] = {
    var table = [UInt16](repeating: 0, count: Int(tableEnd - tableStart))
    func set(_ scalar: Unicode.Scalar, letter: UInt8, tone: UInt8) {
      let value = scalar.value
      guard value >= tableStart, value < tableEnd else { return }
      table[Int(value - tableStart)] = UInt16(letter) | UInt16(tone) << 8
    }
    let vowels: [(base: String, letter: UInt8)] = [
      ("a", UInt8(ascii: "a")), ("a\u{0302}", UInt8(ascii: "A")), ("a\u{0306}", UInt8(ascii: "B")),
      ("e", UInt8(ascii: "e")), ("e\u{0302}", UInt8(ascii: "E")),
      ("i", UInt8(ascii: "i")),
      ("o", UInt8(ascii: "o")), ("o\u{0302}", UInt8(ascii: "O")), ("o\u{031B}", UInt8(ascii: "P")),
      ("u", UInt8(ascii: "u")), ("u\u{031B}", UInt8(ascii: "U")),
      ("y", UInt8(ascii: "y")),
    ]
    let tones: [(mark: String, tone: UInt8)] = [
      ("", 0), ("\u{0301}", 1), ("\u{0300}", 2), ("\u{0309}", 3), ("\u{0303}", 4), ("\u{0323}", 5),
    ]
    for (base, letter) in vowels {
      for (mark, tone) in tones {
        let lower = (base + mark).precomposedStringWithCanonicalMapping
        for form in [lower, lower.uppercased()] {
          let scalars = form.unicodeScalars
          if scalars.count == 1, let scalar = scalars.first {
            set(scalar, letter: letter, tone: tone)
          }
        }
      }
    }
    set("\u{0111}", letter: UInt8(ascii: "D"), tone: 0)  // đ
    set("\u{0110}", letter: UInt8(ascii: "D"), tone: 0)  // Đ
    return table
  }()
}
