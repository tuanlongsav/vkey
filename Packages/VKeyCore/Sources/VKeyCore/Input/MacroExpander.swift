//
//  MacroExpander.swift
//  vkey
//
//  Tra cứu macro, khớp biến thể hoa chữ đầu (auto-capitalize) và bảo toàn kiểu chữ.
//

import Foundation

/// A text-expansion macro: when the user types `from` as a standalone word, vkey replaces
/// it with `to` before the word-ending key reaches the OS.
/// (`Defaults.Serializable` conformance nằm ở `App/Setting.swift` để `Input/` thuần Foundation.)
public struct Macro: Codable, Hashable, Identifiable {
  public var from: String
  public var to: String
  public var id: UUID = UUID()

  public init(from: String, to: String, id: UUID = UUID()) {
    self.from = from
    self.to = to
    self.id = id
  }
}

/// Hàm thuần; bảng macro lấy từ cài đặt (`cachedMacros` / `cachedMacroIndex`) nằm ở `App/InputSettingsBridge.swift`.
public enum MacroExpander {
  /// Chỉ mục tra cứu O(1) dựng một lần khi danh sách macro thay đổi (tránh `filter` và cấp phát
  /// biến thể viết hoa trên mọi phím kết từ). Giữ đúng thứ tự ưu tiên `.first(where:)` của bản mảng.
  public struct MacroIndex: Sendable {
    private let exact: [String: String]
    private let autoCap: [String: String]

    public var isEmpty: Bool { exact.isEmpty }

    public init(macros: [Macro]) {
      var exact: [String: String] = [:]
      var autoCap: [String: String] = [:]
      exact.reserveCapacity(macros.count)
      autoCap.reserveCapacity(macros.count)
      for m in macros where !m.from.isEmpty && !m.to.isEmpty {
        if exact[m.from] == nil {
          exact[m.from] = m.to
        }
        if let cap = MacroExpander.autoCapitalizedVariant(of: m.from), autoCap[cap] == nil {
          autoCap[cap] = m.to
        }
      }
      self.exact = exact
      self.autoCap = autoCap
    }

    public func macroTarget(for current: String, endingChar: Character) -> String? {
      guard !current.isEmpty, !exact.isEmpty else { return nil }
      if let to = exact[current] {
        return to + String(endingChar)
      }
      if let to = autoCap[current] {
        return MacroExpander.matchCase(of: current, to: to) + String(endingChar)
      }
      return nil
    }

    public func macroTarget(
      for current: String,
      rawKeys: String,
      endingChar: Character
    ) -> String? {
      guard !exact.isEmpty else { return nil }
      if let target = macroTarget(for: current, endingChar: endingChar) {
        return target
      }
      guard rawKeys != current, !rawKeys.isEmpty,
            rawKeys.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
      var raw = rawKeys
      if current.first?.isUppercase == true, let first = raw.first, first.isLowercase {
        raw = first.uppercased() + raw.dropFirst()
      }
      return macroTarget(for: raw, endingChar: endingChar)
    }
  }

  /// Tra macro khớp CHÍNH XÁC từ hiện tại, rồi tới đúng một biến thể bị
  /// auto-capitalize viết hoa chữ đầu (KHÔNG khớp ALL-CAPS có chủ ý).
  public static func macroTarget(
    for current: String,
    endingChar: Character,
    macros: [Macro]
  ) -> String? {
    guard !current.isEmpty else { return nil }
    let usable = macros.filter { !$0.from.isEmpty && !$0.to.isEmpty }

    if let macro = usable.first(where: { $0.from == current }) {
      return macro.to + String(endingChar)
    }

    guard
      let macro = usable.first(where: { Self.autoCapitalizedVariant(of: $0.from) == current })
    else {
      return nil
    }
    return matchCase(of: current, to: macro.to) + String(endingChar)
  }

  /// Như `macroTarget(for:)`, rồi thử chuỗi phím thô nếu chữ trên màn hình không khớp: khoá
  /// macro có phím dấu Telex (`omw` hiện "ơm", `ddc` hiện "đc") vẫn bung như UniKey/OpenKey.
  /// Màn hình viết hoa chữ đầu (tự viết hoa đầu câu) thì phím thô cũng được coi là viết hoa.
  public static func macroTarget(
    for current: String,
    rawKeys: String,
    endingChar: Character,
    macros: [Macro]
  ) -> String? {
    if let target = macroTarget(for: current, endingChar: endingChar, macros: macros) {
      return target
    }
    guard rawKeys != current, !rawKeys.isEmpty,
          rawKeys.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
    var raw = rawKeys
    if current.first?.isUppercase == true, let first = raw.first, first.isLowercase {
      raw = first.uppercased() + raw.dropFirst()
    }
    return macroTarget(for: raw, endingChar: endingChar, macros: macros)
  }

  /// Chuỗi mà auto-capitalize tạo ra từ một trigger: viết hoa ĐÚNG chữ cái đầu.
  public static func autoCapitalizedVariant(of trigger: String) -> String? {
    guard let first = trigger.first, first.isLowercase else { return nil }
    return String(first).uppercased() + trigger.dropFirst()
  }

  /// Diff thay từ trigger bằng phần macro bung ra dùng chung `TextDiff`.
  public static func macroReplacement(
    for current: String,
    endingChar: Character,
    macros: [Macro],
    usesNFC: Bool
  ) -> (backspaceCount: Int, diffChars: [Character])? {
    guard
      let target = macroTarget(for: current, endingChar: endingChar, macros: macros)
    else {
      return nil
    }
    return TextDiff.calcKeyStrokes(from: current, to: target, usesNFC: usesNFC)
  }

  public static func commitReplacementTarget(
    word: String,
    endingChar: Character,
    includeEndingChar: Bool
  ) -> String {
    includeEndingChar ? word + String(endingChar) : word
  }

  /// 4.12: áp kiểu hoa/thường của từ user gõ lên từ thay thế.
  public static func matchCase(of source: String, to replacement: String) -> String {
    guard source.first(where: { $0.isLetter })?.isUppercase == true else {
      return replacement
    }
    let letters = source.filter { $0.isLetter }
    if letters.count > 1, letters.allSatisfy({ $0.isUppercase }) {
      return replacement.uppercased()
    }
    guard let first = replacement.first else { return replacement }
    return String(first).uppercased() + replacement.dropFirst()
  }
}
