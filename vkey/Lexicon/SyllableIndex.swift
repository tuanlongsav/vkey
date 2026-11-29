//
//  SyllableIndex.swift
//  vkey
//
//  Chỉ mục âm tiết thật, bất biến, tra trên đường nóng mỗi phím gõ.
//
//  So "âm tiết thật" theo KHOÁ CHUẨN, không so chuỗi: từ điển nhúng chỉ có kiểu
//  dấu mới (`khoẻ`, `hoà`), so chuỗi sẽ trả phím thô oan cho người đặt dấu kiểu
//  cũ (`khỏe`, `hòa`). Khoá chuẩn không phụ thuộc vị trí đặt dấu thanh, dạng
//  NFC/NFD hay hoa/thường.
//
//  Mã hoá khoá (chuỗi ASCII, thường ≤ 15 byte nên Swift giữ nội tuyến, không cấp
//  phát heap):
//    - mỗi chữ cái một byte: `a`…`z` cho chữ không mũ/móc/trăng; chữ mang dấu
//      phụ viết HOA: `A`=â, `B`=ă, `E`=ê, `O`=ô, `P`=ơ, `U`=ư, `D`=đ;
//    - cuối cùng một chữ số thanh: `0` ngang, `1` sắc, `2` huyền, `3` hỏi,
//      `4` ngã, `5` nặng.
//  Ví dụ: `khoẻ`, `khỏe`, `KHOẺ` → `khoe3`; `người` → `ngUPi2`; `đa` → `Da0`.
//  Như vậy khoá = (chữ gập dấu, thanh, vị trí + loại mũ/móc/trăng, có đ hay không).
//

import Foundation

struct SyllableIndex: Sendable {
  /// Khoá chuẩn của mọi âm tiết thật.
  private let realKeys: Set<String>
  /// Khoá của mọi chuỗi "đang gõ dở" còn đường tới một âm tiết thật: mỗi tiền tố
  /// (theo chữ) của âm tiết thật, với mọi tập con dấu phụ của tiền tố đó (dấu
  /// phụ chưa gõ có thể gõ thêm sau), thanh ngang hoặc đúng thanh của âm tiết
  /// (thanh nhảy chỗ khi gõ thêm nên không xét vị trí).
  private let reachKeys: Set<String>

  /// Chỉ mục rỗng — chưa dựng xong. Hành xử "không có từ lạ": `isReal` và
  /// `canReach` luôn trả `true` (thà bỏ sót còn hơn trả phím thô oan).
  static let empty = SyllableIndex(realKeys: [], reachKeys: [])

  var isEmpty: Bool { realKeys.isEmpty }

  /// Số âm tiết thật (khác khoá chuẩn) trong chỉ mục.
  var syllableCount: Int { realKeys.count }

  /// Số khoá "còn đường gõ tiếp" (để đo bộ nhớ).
  var reachKeyCount: Int { reachKeys.count }

  private init(realKeys: Set<String>, reachKeys: Set<String>) {
    self.realKeys = realKeys
    self.reachKeys = reachKeys
  }

  /// `words`: từ/âm tiết tiếng Việt; từ nhiều âm tiết (cách bởi khoảng trắng
  /// hoặc `-`) được tách lấy từng âm tiết. Mục không phải âm tiết chữ cái bị bỏ.
  init(words: some Sequence<String>) {
    self.init(words: words, denying: [String]())
  }

  /// Như `init(words:)` nhưng loại các âm tiết có khoá trùng một mục `denying`
  /// gồm đúng một âm tiết (từ điển cá nhân "chặn"); mục chặn nhiều âm tiết không
  /// loại các âm tiết thành phần.
  init(words: some Sequence<String>, denying denied: some Sequence<String>) {
    var deniedKeys = Set<String>()
    for entry in denied {
      let parts = Self.syllables(in: entry)
      if parts.count == 1, let key = Self.canonicalKey(String(parts[0])) {
        deniedKeys.insert(key)
      }
    }

    var real = Set<String>()
    var reach = Set<String>()
    for word in words {
      for part in Self.syllables(in: word) {
        guard let (letters, tone) = Self.decodeToArray(String(part)) else { continue }
        let key = Self.key(letters[...], tone: tone)
        guard !deniedKeys.contains(key), real.insert(key).inserted else { continue }
        Self.insertReachKeys(letters: letters, tone: tone, into: &reach)
      }
    }
    self.init(realKeys: real, reachKeys: reach)
  }

  // MARK: - Tra

  /// Khoá chuẩn, `nil` nếu `syllable` không phải một âm tiết chữ cái (rỗng, có
  /// chữ số/khoảng trắng/dấu câu, chữ ngoài bảng tiếng Việt, hai dấu thanh…).
  static func canonicalKey(_ syllable: String) -> String? {
    var ok = false
    let key = String(unsafeUninitializedCapacity: syllable.utf8.count + 1) { out in
      guard let (count, tone) = decode(syllable, into: out), count < out.count else { return 0 }
      out[count] = 0x30 &+ tone
      ok = true
      return count + 1
    }
    return ok ? key : nil
  }

  /// `syllable` là âm tiết thật (không phân biệt kiểu dấu cũ/mới, NFC/NFD,
  /// hoa/thường): `khoẻ` ≡ `khỏe`, `hoà` ≡ `hòa`, `THÌ` ≡ `thì`.
  /// Chỉ mục rỗng → `true`.
  func isReal(_ syllable: String) -> Bool {
    if realKeys.isEmpty { return true }
    guard let key = Self.canonicalKey(syllable) else { return false }
    return realKeys.contains(key)
  }

  /// Còn đường gõ tiếp tới một âm tiết thật: `s` (chuỗi ĐÃ biến đổi đang gõ dở)
  /// là tiền tố theo chữ gập dấu của ít nhất một âm tiết thật mà
  ///   - mọi mũ/móc/trăng/đ đã có trong `s` có đúng ở vị trí đó của âm tiết thật
  ///     (dấu phụ chưa gõ thì có thể gõ thêm sau), và
  ///   - thanh đã có (nếu không phải ngang) đúng là thanh của âm tiết thật, KHÔNG
  ///     xét vị trí (thanh nhảy chỗ khi gõ thêm: `hoà` → `hoàn`).
  /// `tìe`, `thì`, `ngư`, `ư`, `nguyê`, `đ`, `gi`, `qu` → `true`; `thưk`, `qưa` → `false`.
  /// Chuỗi rỗng hoặc chỉ mục rỗng → `true`.
  func canReach(_ s: String) -> Bool {
    if reachKeys.isEmpty || s.isEmpty { return true }
    guard let key = Self.canonicalKey(s) else { return false }
    return reachKeys.contains(key)
  }

  // MARK: - Dựng

  private static func syllables(in word: String) -> [Substring] {
    word.split(whereSeparator: { $0.isWhitespace || $0 == "-" })
  }

  private static func decodeToArray(_ syllable: String) -> ([UInt8], UInt8)? {
    var buffer = [UInt8](repeating: 0, count: syllable.utf8.count)
    let result = buffer.withUnsafeMutableBufferPointer { decode(syllable, into: $0) }
    guard let (count, tone) = result else { return nil }
    buffer.removeSubrange(count...)
    return (buffer, tone)
  }

  private static func key(_ letters: ArraySlice<UInt8>, tone: UInt8) -> String {
    var bytes = Array(letters)
    bytes.append(0x30 &+ tone)
    return String(decoding: bytes, as: UTF8.self)
  }

  /// Số dấu phụ tối đa trong một tiền tố được liệt kê mọi tập con (âm tiết tiếng
  /// Việt có nhiều nhất 3: `đường`); vượt ngưỡng (mục lạ từ từ điển cá nhân) chỉ
  /// thêm hai biến thể đủ dấu phụ / không dấu phụ.
  private static let maxEnumeratedModifiers = 4

  private static func insertReachKeys(letters: [UInt8], tone: UInt8, into reach: inout Set<String>) {
    for length in 1...letters.count {
      let prefix = letters[0..<length]
      let modified = prefix.indices.filter { isModified(prefix[$0]) }
      let hasVowel = prefix.contains { isVowel($0) }
      let full = (1 << modified.count) - 1
      let masks = modified.count <= maxEnumeratedModifiers ? Array(0...full) : [0, full]
      for mask in masks {
        var bytes = Array(prefix)
        for (bit, position) in modified.enumerated() where mask & (1 << bit) == 0 {
          bytes[position] = baseLetter(bytes[position])
        }
        reach.insert(key(bytes[...], tone: 0))
        if tone != 0, hasVowel {
          reach.insert(key(bytes[...], tone: tone))
        }
      }
    }
  }

  // MARK: - Giải mã chữ

  /// Ghi các chữ (đã gắn mũ/móc/trăng/đ, theo bảng mã ở đầu tệp) vào `out`, trả
  /// số chữ và thanh. `nil` nếu không phải âm tiết chữ cái. Nhận cả NFC lẫn NFD
  /// (dấu kết hợp theo sau chữ gốc, theo bất kỳ thứ tự nào).
  private static func decode(
    _ s: String, into out: UnsafeMutableBufferPointer<UInt8>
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

  /// Chữ mang mũ/móc/trăng/đ được mã hoá HOA.
  private static func isModified(_ letter: UInt8) -> Bool {
    letter >= UInt8(ascii: "A") && letter <= UInt8(ascii: "Z")
  }

  private static func baseLetter(_ letter: UInt8) -> UInt8 {
    switch letter {
    case UInt8(ascii: "A"), UInt8(ascii: "B"): return UInt8(ascii: "a")
    case UInt8(ascii: "E"): return UInt8(ascii: "e")
    case UInt8(ascii: "O"), UInt8(ascii: "P"): return UInt8(ascii: "o")
    case UInt8(ascii: "U"): return UInt8(ascii: "u")
    case UInt8(ascii: "D"): return UInt8(ascii: "d")
    default: return letter
    }
  }

  private static func isVowel(_ letter: UInt8) -> Bool {
    switch baseLetter(letter) {
    case UInt8(ascii: "a"), UInt8(ascii: "e"), UInt8(ascii: "i"),
      UInt8(ascii: "o"), UInt8(ascii: "u"), UInt8(ascii: "y"):
      return true
    default:
      return false
    }
  }

  // MARK: - Bảng chữ dựng sẵn

  private static let tableStart: UInt32 = 0x00C0
  private static let tableEnd: UInt32 = 0x1EFA  // sau `ỹ` U+1EF9

  /// Chữ tiếng Việt dựng sẵn (U+00C0…U+1EF9) → `mã chữ | thanh << 8`; 0 = không
  /// phải chữ tiếng Việt. Sinh từ NFC của (nguyên âm + dấu phụ + thanh), hoa và
  /// thường, cộng `đ`/`Đ` — không chép tay để khỏi sót.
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
