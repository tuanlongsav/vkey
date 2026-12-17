//
//  MacroImportExportService.swift
//  vkey
//
//  Nghiệp vụ xuất / nhập danh sách macro (JSON của vkey và `.txt` UniKey / OpenKey),
//  tách ra khỏi `VKMacroTab.swift` để cô lập khỏi SwiftUI View và kiểm thử độc lập.
//

import Foundation
import VKeyCore

enum MacroImportExportService {
  struct ImportOutcome: Equatable {
    /// Danh sách macro sau khi gộp; `nil` nếu không có mục mới nào được thêm (hoặc lỗi).
    let updatedMacros: [Macro]?
    let added: Int
    let duplicates: Int
    let invalid: Int
    let statusMessage: String
  }

  /// Thông báo trạng thái sau khi xuất JSON (kết quả từ `FileExportService.exportJSON`).
  static func jsonExportStatus(count: Int, result: Result<URL, Error>) -> String {
    switch result {
    case .success:
      return "Đã xuất \(count) macro."
    case .failure(let error):
      return "Lỗi xuất: \(error.localizedDescription)"
    }
  }

  /// Xuất macro sang tệp `.txt` định dạng UniKey / OpenKey tại `url` và trả thông báo trạng thái.
  static func exportText(_ macros: [Macro], to url: URL) -> String {
    let result = MacroTextFormat.export(macros)
    do {
      try result.data.write(to: url, options: .atomic)
      return "Đã xuất \(result.written) macro dạng UniKey/OpenKey"
        + (result.skipped > 0 ? ", bỏ \(result.skipped) macro có dấu : hoặc xuống dòng." : ".")
    } catch {
      return "Lỗi xuất: \(error.localizedDescription)"
    }
  }

  /// Đọc dữ liệu tệp tại `url` (JSON khi phần mở rộng `.json`, ngược lại `.txt` UniKey/OpenKey)
  /// rồi gộp vào `existing` (bỏ qua mục trùng).
  static func importFile(at url: URL, into existing: [Macro]) -> ImportOutcome {
    do {
      let data = try Data(contentsOf: url)
      let isJSON = url.pathExtension.lowercased() == "json"
      return importData(data, isJSON: isJSON, into: existing)
    } catch {
      return ImportOutcome(
        updatedMacros: nil, added: 0, duplicates: 0, invalid: 0,
        statusMessage: "Lỗi nhập: \(error.localizedDescription)")
    }
  }

  /// Giải mã `data` (JSON hoặc `.txt` UniKey / OpenKey) và gộp vào `existing`.
  static func importData(
    _ data: Data, isJSON: Bool, into existing: [Macro]
  ) -> ImportOutcome {
    do {
      let imported: [Macro]
      var invalidLines = 0
      var duplicateLines = 0
      if isJSON {
        imported = try JSONDecoder().decode([Macro].self, from: data)
      } else {
        let parsed = try MacroTextFormat.parse(data)
        guard !parsed.isLegacyVIQR else {
          return ImportOutcome(
            updatedMacros: nil, added: 0, duplicates: 0, invalid: 0,
            statusMessage: "Tệp dùng mã VIQR. Hãy xuất lại macro ở dạng Unicode UTF-8 rồi nhập lại.")
        }
        imported = parsed.macros
        invalidLines = parsed.invalidLines
        duplicateLines = parsed.duplicateLines
      }

      let merged = MacroTextFormat.mergeSkippingDuplicates(existing: existing, imported: imported)
      let duplicates = duplicateLines + merged.duplicates
      let invalid = invalidLines + merged.invalid
      var results = ["Đã thêm \(merged.added) macro"]
      if duplicates > 0 { results.append("bỏ qua \(duplicates) mục trùng") }
      if invalid > 0 { results.append("bỏ qua \(invalid) mục không hợp lệ") }
      return ImportOutcome(
        updatedMacros: merged.added > 0 ? merged.macros : nil,
        added: merged.added,
        duplicates: duplicates,
        invalid: invalid,
        statusMessage: results.joined(separator: ", ") + "."
      )
    } catch MacroTextFormat.ParseError.unreadableEncoding {
      return ImportOutcome(
        updatedMacros: nil, added: 0, duplicates: 0, invalid: 0,
        statusMessage: "Lỗi nhập: tệp không phải UTF-8 hoặc UTF-16.")
    } catch {
      return ImportOutcome(
        updatedMacros: nil, added: 0, duplicates: 0, invalid: 0,
        statusMessage: "Lỗi nhập: \(error.localizedDescription)")
    }
  }
}
