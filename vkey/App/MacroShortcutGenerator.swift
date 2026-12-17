//
//  MacroShortcutGenerator.swift
//  vkey
//
//  Nghiệp vụ sinh phím tắt gợi ý không trùng từ danh sách từ/cụm thường gõ,
//  tách ra khỏi `MacroSuggestionSheet.swift` để kiểm thử độc lập.
//

import Foundation
import VKeyCore

struct MacroSuggestionItem: Identifiable, Equatable {
  let id: String
  let word: String
  let count: Int
  var from: String
  var added: Bool = false
}

enum MacroShortcutGenerator {
  /// Sinh danh sách gợi ý macro từ danh sách cụm và từ thường gõ, loại các mục
  /// đã có sẵn trong `existingMacros` (theo `to.lowercased()`) và bảo đảm phím tắt
  /// đề xuất không đụng các phím tắt hiện có hay đụng nhau.
  static func generateSuggestions(
    phrases: [WordCount],
    words: [WordCount],
    existingMacros: [Macro]
  ) -> [MacroSuggestionItem] {
    let aggregated = phrases + words
    let existingTo = Set(existingMacros.map { $0.to.lowercased() })
    var existingFrom = Set(existingMacros.map { $0.from.lowercased() })

    return aggregated.compactMap { wc in
      guard !existingTo.contains(wc.word.lowercased()) else { return nil }
      let suggested = uniqueShortcut(for: wc.word, taken: &existingFrom)
      return MacroSuggestionItem(id: wc.word, word: wc.word, count: wc.count, from: suggested)
    }
  }

  /// Lấy chữ cái đầu không dấu của từng âm tiết (tối đa 5 ký tự) và thêm hậu tố số
  /// nếu đã có trong `taken`, rồi ghi nhận vào `taken`.
  static func uniqueShortcut(for word: String, taken: inout Set<String>) -> String {
    let tokens = word
      .lowercased()
      .folding(options: .diacriticInsensitive, locale: .current)
      .split(separator: " ")
    let prefix = tokens
      .compactMap { $0.first.map(String.init) }
      .joined()
    let base = String(prefix.prefix(5))
    guard !base.isEmpty else { return "" }
    var candidate = base
    var suffix = 1
    while taken.contains(candidate) {
      candidate = "\(base)\(suffix)"
      suffix += 1
      if suffix > 99 { break }
    }
    taken.insert(candidate)
    return candidate
  }

  /// Trả về `Macro` mới (đã trim `from`) nếu hợp lệ và chưa trùng `from` trong `existingMacros`.
  static func makeMacro(
    from rawShortcut: String,
    word: String,
    existingMacros: [Macro]
  ) -> Macro? {
    let from = rawShortcut.trimmingCharacters(in: .whitespaces)
    guard !from.isEmpty, !existingMacros.contains(where: { $0.from == from }) else { return nil }
    return Macro(from: from, to: word)
  }
}
