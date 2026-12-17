//
//  PersonalDictionaryService.swift
//  vkey
//
//  Thêm chữ đang bôi đen vào từ điển cá nhân (danh sách "Cho phép") qua menu
//  Dịch vụ của macOS: bôi đen → chuột phải › Dịch vụ › "vkey: Thêm vào từ điển cá nhân".
//  Khai báo dịch vụ ở `Info.plist` (`NSServices`, `NSMessage` = `addToPersonalDictionary`).
//

import AppKit
import Defaults
import Foundation
import os.log

enum PersonalDictionaryService {
  /// Từ ghép tối đa nhận trong một lần (bôi đen nhầm cả trang thì không đổ vào từ điển).
  static let maxWordsPerSelection = 50

  /// Tách chữ bôi đen thành các từ: bỏ dấu câu và số ở hai đầu, chữ thường, NFC, bỏ trùng
  /// (giữ thứ tự). Từ phải toàn chữ cái (kể cả chữ có dấu), dài 1–30 ký tự.
  static func words(fromSelection text: String) -> [String] {
    var seen = Set<String>()
    var result: [String] = []
    let separators = CharacterSet.whitespacesAndNewlines
    for piece in text.components(separatedBy: separators) {
      let trimmed = piece.trimmingCharacters(
        in: CharacterSet.letters.inverted)
      let word = trimmed.precomposedStringWithCanonicalMapping.lowercased()
      guard !word.isEmpty, word.count <= 30, word.allSatisfy(\.isLetter) else { continue }
      if seen.insert(word).inserted {
        result.append(word)
      }
    }
    return result
  }

  struct AddResult: Equatable {
    var added: [String]
    var alreadyPresent: Int
  }

  /// Chuẩn hoá một từ nhập tay ở trình quản lý từ điển cá nhân.
  static func normalizeEditorWord(_ raw: String) -> String {
    raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
  }

  /// Tách nội dung tệp văn bản/CSV (phân tách bằng xuống dòng hoặc dấu `,`) thành danh sách
  /// từ đã chuẩn hoá (giữ thứ tự, loại mục rỗng) để gộp vào từ điển cá nhân.
  static func parseDelimitedWords(_ content: String) -> [String] {
    let separators = CharacterSet.newlines.union(CharacterSet(charactersIn: ","))
    return content
      .components(separatedBy: separators)
      .map(normalizeEditorWord)
      .filter { !$0.isEmpty }
  }

  /// Thêm vào `existing` các từ chưa có; trả danh sách mới và kết quả.
  static func merge(_ words: [String], into existing: [String]) -> (list: [String], result: AddResult) {
    var list = existing
    var present = Set(existing)
    var added: [String] = []
    var already = 0
    for word in words {
      if present.insert(word).inserted {
        list.append(word)
        added.append(word)
      } else {
        already += 1
      }
    }
    return (list, AddResult(added: added, alreadyPresent: already))
  }

  /// Thêm chữ bôi đen vào danh sách "Cho phép"; `nil` khi không có từ hợp lệ hoặc quá nhiều từ.
  @discardableResult
  static func addSelection(_ text: String) -> AddResult? {
    let words = words(fromSelection: text)
    guard !words.isEmpty, words.count <= maxWordsPerSelection else { return nil }
    let merged = merge(words, into: Defaults[.userAllowWords])
    if !merged.result.added.isEmpty {
      Defaults[.userAllowWords] = merged.list
    }
    return merged.result
  }

  /// Câu báo trên HUD.
  static func message(for result: AddResult?) -> (title: String, message: String, success: Bool) {
    guard let result else {
      return (
        "Không thêm được",
        "Bôi đen từ 1 đến \(maxWordsPerSelection) từ (chỉ chữ cái) rồi chọn lại.",
        false)
    }
    if result.added.isEmpty {
      return ("Từ điển cá nhân", "Các từ này đã có trong danh sách Cho phép.", true)
    }
    let shown = result.added.prefix(5).joined(separator: ", ")
    let more = result.added.count > 5 ? "…" : ""
    return ("Đã thêm \(result.added.count) từ", "\(shown)\(more)", true)
  }
}

/// Đối tượng nhận lệnh từ menu Dịch vụ (`NSApp.servicesProvider`).
@MainActor
final class VKServicesProvider: NSObject {
  static let shared = VKServicesProvider()

  @objc func addToPersonalDictionary(
    _ pboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    guard let text = pboard.string(forType: .string) else {
      error.pointee = "Không đọc được chữ đã chọn." as NSString
      return
    }
    let feedback = PersonalDictionaryService.message(
      for: PersonalDictionaryService.addSelection(text))
    NoticeHUDWindow.shared.show(
      message: feedback.message, title: feedback.title,
      style: feedback.success ? .success : .warning)
  }

  /// Gắn bộ nhận và nhờ macOS đọc lại danh sách dịch vụ của app.
  static func install() {
    NSApp.servicesProvider = shared
    NSUpdateDynamicServices()
  }
}
