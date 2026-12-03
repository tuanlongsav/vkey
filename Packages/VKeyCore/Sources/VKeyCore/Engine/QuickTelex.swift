//
//  QuickTelex.swift
//  vkey
//
//  Gõ tắt kiểu UniKey cho Telex (6.0, mặc định tắt):
//  - phụ âm đầu gõ đúp (`EngineOptions.quickInitialDoubles`): cc→ch gg→gi kk→kh nn→ng qq→qu pp→ph tt→th;
//  - phụ âm đầu nhanh (`quickConsonants`): f→ph j→gi w→qu khi phím kế là nguyên âm
//    (j còn nhận phím thanh: `jf` → "gì"); w→qu chỉ khi bật "Phụ âm z, w, j, f" (tắt thì w là ư);
//  - phụ âm cuối nhanh (`quickConsonants`): g→ng h→nh k→ch ngay sau nguyên âm chưa có phụ âm cuối.
//
//  Chỉ đổi `TiengVietState` (chữ engine thấy); `WordBuffer.keys` vẫn là phím thô, nên khôi phục
//  tiếng Anh và trả phím thô ra đúng những phím đã gõ (`file` → "file", không phải "phile").
//

import Foundation

enum QuickTelex {
  /// Phụ âm đầu gõ đúp → phụ âm ghép. Cũng là các cặp `WordBuffer` thôi coi là cụm bất khả.
  static let initialDoubles: [Character: String] = [
    "c": "ch", "g": "gi", "k": "kh", "n": "ng", "q": "qu", "p": "ph", "t": "th",
  ]
  static let quickInitials: [Character: String] = ["f": "ph", "j": "gi", "w": "qu"]
  static let quickFinals: [Character: String] = ["g": "ng", "h": "nh", "k": "ch"]

  private static let vowels: Set<Character> = ["a", "e", "i", "o", "u", "y"]

  /// Cặp hai phím đầu `prefix2` (chữ thường) là phụ âm đầu gõ đúp đang bật.
  static func isInitialDouble(_ prefix2: String, options: EngineOptions) -> Bool {
    guard options.quickInitialDoubles, prefix2.count == 2,
          let first = prefix2.first, prefix2.last == first
    else { return false }
    return initialDoubles[first] != nil
  }

  /// Phím đầu từ `first` có thể là phụ âm đầu nhanh (f/j; w không vào đây vì w không bị
  /// `WordBuffer` chặn ở vị trí đầu khi công tắc z/w/j/f bật, còn tắt thì w là ư).
  static func isQuickInitialCandidate(_ first: Character, options: EngineOptions) -> Bool {
    guard options.quickConsonants, let lower = first.lowercased().first else { return false }
    return lower == "f" || lower == "j"
  }

  /// Áp gõ tắt TRƯỚC khi Telex xử lý `char`.
  /// - `.replace(state)`: phím đã được tiêu thụ (phụ âm đầu gõ đúp, phụ âm cuối nhanh).
  /// - `.rewrite(state)`: phụ âm đầu nhanh vừa được thay; `char` còn phải xử lý tiếp trên state mới.
  enum Action {
    case replace(TiengVietState)
    case rewrite(TiengVietState)
  }

  static func apply(char: Character, state: TiengVietState, options: EngineOptions) -> Action? {
    guard options.hasQuickTyping, let lower = char.lowercased().first else { return nil }

    if state.chuKhongDau.count == 1, let first = state.chuKhongDau.first,
       let firstLower = first.lowercased().first, !state.gachD
    {
      // cc → ch …
      if options.quickInitialDoubles, firstLower == lower, let exp = initialDoubles[lower] {
        let upperTail = first.isUppercase && char.isUppercase
        return .replace(build(exp, firstUpper: first.isUppercase, tailUpper: upperTail))
      }
      // f/j/w + nguyên âm → ph/gi/qu + nguyên âm.
      if options.quickConsonants, let exp = quickInitials[firstLower],
         acceptsAfterQuickInitial(firstLower, next: lower, options: options)
      {
        let upperTail = first.isUppercase && char.isUppercase
        return .rewrite(build(exp, firstUpper: first.isUppercase, tailUpper: upperTail))
      }
    }

    // g/h/k ngay sau nguyên âm → ng/nh/ch.
    if options.quickConsonants, let exp = quickFinals[lower] {
      let thanhPhan = state.thanhPhanTieng
      if !thanhPhan.nguyenAm.isEmpty, thanhPhan.phuAmCuoi.isEmpty, thanhPhan.conLai.isEmpty {
        let letters = Array(char.isUppercase ? exp.uppercased() : exp)
        var next = state
        for letter in letters { next = next.push(letter, options: options) }
        return .replace(next)
      }
    }
    return nil
  }

  private static func acceptsAfterQuickInitial(
    _ first: Character, next: Character, options: EngineOptions
  ) -> Bool {
    switch first {
    case "f": return vowels.contains(next)
    case "j": return vowels.contains(next) || "sfrx".contains(next)
    case "w": return options.allowedZWJF && vowels.contains(next) && next != "u"
    default: return false
    }
  }

  /// State mới chỉ gồm phụ âm ghép `exp` (2 chữ), giữ hoa/thường theo phím gõ.
  private static func build(_ exp: String, firstUpper: Bool, tailUpper: Bool) -> TiengVietState {
    let chars = Array(exp)
    let head = firstUpper ? Character(chars[0].uppercased()) : chars[0]
    let tail = tailUpper ? Character(chars[1].uppercased()) : chars[1]
    // Không truyền options: các chữ này đều là phụ âm đầu hợp lệ, parser cho cùng kết quả.
    return TiengVietState.empty.push(head).push(tail)
  }
}
