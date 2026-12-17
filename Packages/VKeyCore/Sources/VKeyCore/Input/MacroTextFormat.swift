//
//  MacroTextFormat.swift
//  VKeyCore
//
//  Tệp macro dạng văn bản của UniKey / OpenKey (6.0): đọc, ghi và gộp vào bảng macro.
//
//  Định dạng (đối chiếu mã nguồn, 2026-12-03):
//  - UniKey `ukengine/mactab.cpp` (bản Debian fcitx-unikey 0.2.7+git20220410):
//    `readHeader` bỏ BOM UTF-8, coi dòng đầu là tiêu đề nếu có `***` rồi `version=N`;
//    N = 1 (`UKMACRO_VERSION_UTF8`) là UTF-8, thiếu tiêu đề/khác 1 là VIQR cũ. Mỗi dòng sau:
//    bỏ `\n`/`\r` cuối, tách ở dấu `:` ĐẦU TIÊN (phần sau giữ nguyên, kể cả `:` khác), dòng
//    không có `:` bị bỏ; không cắt khoảng trắng. Ghi: `DO NOT DELETE THIS LINE*** version=1 ***`
//    (bản Windows thêm BOM + `;` phía trước), mỗi dòng `tắt:đầy đủ`, xuống dòng LF.
//  - OpenKey `Sources/OpenKey/engine/Macro.cpp`: `saveToFile` ghi
//    `;Compatible OpenKey Macro Data file for UniKey*** version=1 ***` rồi `tắt:đầy đủ` (LF,
//    không BOM); `readFromFile` luôn bỏ dòng 1, tách ở `:` đầu tiên, bỏ tên rỗng, trùng tên
//    thì giữ dòng đầu.
//
//  vkey đọc rộng hơn cả hai: BOM UTF-8 / UTF-16 LE / UTF-16 BE, dòng `;…` là chú thích (tiêu
//  đề bản Windows), dòng rỗng bỏ qua, CRLF. Ghi theo dạng cả hai cùng đọc được: BOM UTF-8 +
//  tiêu đề `;DO NOT DELETE THIS LINE*** version=1 ***` (UniKey bỏ BOM rồi nhận `version=1`;
//  OpenKey bỏ nguyên dòng 1) + các dòng LF.
//

import Foundation

public enum MacroTextFormat {
  public static let header = ";DO NOT DELETE THIS LINE*** version=1 ***"

  public enum ParseError: Error, Equatable {
    /// Không giải mã được (không phải UTF-8/UTF-16).
    case unreadableEncoding
  }

  public struct ParseResult: Equatable {
    public var macros: [Macro]
    /// Dòng có nội dung nhưng không đúng dạng `tắt:đầy đủ`.
    public var invalidLines: Int
    /// Dòng có cùng phần tắt với một dòng đã đọc, không phân biệt hoa/thường.
    public var duplicateLines: Int
    public var skippedLines: Int { invalidLines + duplicateLines }
    /// Tiêu đề UniKey có `version` khác 1: nội dung là VIQR cũ, vkey không chuyển mã.
    public var isLegacyVIQR: Bool

    public static func == (lhs: ParseResult, rhs: ParseResult) -> Bool {
      lhs.invalidLines == rhs.invalidLines && lhs.duplicateLines == rhs.duplicateLines
        && lhs.isLegacyVIQR == rhs.isLegacyVIQR
        && lhs.macros.map { [$0.from, $0.to] } == rhs.macros.map { [$0.from, $0.to] }
    }
  }

  // MARK: - Đọc

  public static func decode(_ data: Data) throws -> String {
    let bytes = [UInt8](data.prefix(4))
    // Từ chối rõ BOM UTF-32 LE (`FF FE 00 00`) và UTF-32 BE (`00 00 FE FF`) trước khi kiểm
    // UTF-16 LE (`FF FE`) để không giải mã nhầm thành chuỗi đầy ký tự NUL.
    if bytes.starts(with: [0xFF, 0xFE, 0x00, 0x00]) || bytes.starts(with: [0x00, 0x00, 0xFE, 0xFF]) {
      throw ParseError.unreadableEncoding
    }
    if bytes.starts(with: [0xEF, 0xBB, 0xBF]) {
      guard let s = String(data: data.dropFirst(3), encoding: .utf8) else {
        throw ParseError.unreadableEncoding
      }
      return s
    }
    if bytes.starts(with: [0xFF, 0xFE]) {
      guard let s = String(data: data.dropFirst(2), encoding: .utf16LittleEndian) else {
        throw ParseError.unreadableEncoding
      }
      return s
    }
    if bytes.starts(with: [0xFE, 0xFF]) {
      guard let s = String(data: data.dropFirst(2), encoding: .utf16BigEndian) else {
        throw ParseError.unreadableEncoding
      }
      return s
    }
    guard let s = String(data: data, encoding: .utf8) else { throw ParseError.unreadableEncoding }
    return s
  }

  public static func parse(_ data: Data) throws -> ParseResult {
    parse(text: try decode(data))
  }

  public static func parse(text: String) -> ParseResult {
    var macros: [Macro] = []
    var seen = Set<String>()
    var invalidLines = 0
    var duplicateLines = 0
    var legacy = false
    // LF, CRLF (với Swift `"\r\n"` là MỘT `Character`) hoặc CR đều là xuống dòng.
    let lines = text.split(
      omittingEmptySubsequences: false,
      whereSeparator: { $0 == "\n" || $0 == "\r\n" || $0 == "\r" })
    for (index, line) in lines.enumerated() {
      if index == 0, let version = headerVersion(line) {
        legacy = version != 1
        continue
      }
      if line.trimmingCharacters(in: .whitespaces).isEmpty || line.hasPrefix(";") { continue }
      guard let colon = line.firstIndex(of: ":") else {
        invalidLines += 1
        continue
      }
      let from = line[..<colon].trimmingCharacters(in: .whitespaces)
      guard !from.isEmpty else {
        invalidLines += 1
        continue
      }
      let to = String(line[line.index(after: colon)...])
      guard !to.isEmpty else {
        invalidLines += 1
        continue
      }
      guard seen.insert(from.lowercased()).inserted else {
        duplicateLines += 1
        continue
      }
      macros.append(Macro(from: from, to: to))
    }
    return ParseResult(
      macros: macros, invalidLines: invalidLines, duplicateLines: duplicateLines, isLegacyVIQR: legacy)
  }

  /// `version=N` của dòng tiêu đề UniKey/OpenKey (`…***` rồi `version=N`), `nil` nếu không phải.
  static func headerVersion(_ line: Substring) -> Int? {
    guard let stars = line.range(of: "***"),
          !line[..<stars.lowerBound].contains(":") else { return nil }
    let rest = line[stars.upperBound...].drop(while: { $0 == " " })
    guard rest.hasPrefix("version=") else { return nil }
    let digits = rest.dropFirst("version=".count).prefix(while: { $0.isASCII && $0.isNumber })
    return Int(digits)
  }

  // MARK: - Ghi

  public struct ExportResult {
    public var data: Data
    public var written: Int
    /// Macro không ghi được: phần tắt rỗng / bắt đầu bằng `;` / chứa `:` / xuống dòng,
    /// hoặc phần đầy đủ rỗng / có xuống dòng.
    public var skipped: Int
  }

  public static func export(_ macros: [Macro]) -> ExportResult {
    var lines = [header]
    var skipped = 0
    for m in macros {
      let from = m.from.trimmingCharacters(in: .whitespaces)
      let breaksLine: (String) -> Bool = { $0.contains(where: \.isNewline) }
      guard !from.isEmpty, !m.to.isEmpty, !from.hasPrefix(";"),
            !from.contains(":"), !breaksLine(from), !breaksLine(m.to)
      else {
        skipped += 1
        continue
      }
      lines.append("\(from):\(m.to)")
    }
    var data = Data([0xEF, 0xBB, 0xBF])
    data.append(Data((lines.joined(separator: "\n") + "\n").utf8))
    return ExportResult(data: data, written: lines.count - 1, skipped: skipped)
  }

  // MARK: - Gộp

  /// Gộp như nhập JSON ở tab Macro: thêm macro mới vào cuối, bỏ qua phần tắt đã có
  /// (so không phân biệt hoa/thường) và phần tắt rỗng. Trả bảng mới và số lượng theo kết quả.
  public static func mergeSkippingDuplicates(
    existing: [Macro], imported: [Macro]
  ) -> (macros: [Macro], added: Int, duplicates: Int, invalid: Int) {
    var result = existing
    var keys = Set(existing.map { $0.from.lowercased() })
    var duplicates = 0
    var invalid = 0
    for m in imported {
      guard !m.from.isEmpty, !m.to.isEmpty else {
        invalid += 1
        continue
      }
      guard keys.insert(m.from.lowercased()).inserted else {
        duplicates += 1
        continue
      }
      result.append(m)
    }
    return (result, result.count - existing.count, duplicates, invalid)
  }
}
