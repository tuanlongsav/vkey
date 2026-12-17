//
//  UnknownSyllablePolicy.swift
//  vkey — Chính sách cho "từ lạ": chữ có dấu nhưng không phải âm tiết tiếng Việt thật.
//  (`Defaults.Serializable` conformance nằm ở `App/Setting.swift` để `Input/` thuần Foundation.)
//

import Foundation

/// Cách xử lý chữ có dấu nhưng không phải âm tiết tiếng Việt thật ("từ lạ").
public enum UnknownSyllablePolicy: String, CaseIterable, Sendable {
  case restoreRaw        // Trả phím thô khi xuống từ (mặc định)
  case blockWhileTyping  // Chặn ngay khi gõ: khoá phím thô khi không còn đường tới âm tiết thật
  case autoCorrect       // Tự sửa khi có một ứng viên / lỗi lặp phím chắc chắn, không thì trả phím thô
  case notifyOnly        // Giữ nguyên, hiện HUD gợi ý (kể cả khi HUD đang tắt)

  public var title: String {
    switch self {
    case .restoreRaw: return "Trả phím thô"
    case .blockWhileTyping: return "Chặn khi gõ"
    case .autoCorrect: return "Tự sửa"
    case .notifyOnly: return "Chỉ báo"
    }
  }

  public var detail: String {
    switch self {
    case .restoreRaw:
      return "Khi xuống từ, trả lại phím thô đã gõ nếu chữ không phải âm tiết tiếng Việt."
    case .blockWhileTyping:
      return "Ngay khi gõ, nếu không còn đường tới âm tiết tiếng Việt thì giữ phím thô."
    case .autoCorrect:
      return "Tự sửa khi chỉ có một ứng viên hoặc lỗi gõ lặp phím rõ ràng; không thì trả lại phím thô."
    case .notifyOnly:
      return "Giữ nguyên chữ đã gõ và hiện gợi ý sửa (kể cả khi HUD đang tắt)."
    }
  }
}

/// Miễn trừ chung của chính sách "Từ lạ" theo HÌNH DẠNG chữ (dùng chung cho chặn khi gõ
/// trong `WordBuffer` và quyết định lúc xuống từ trong `SpellDecisionEngine`). Miễn trừ
/// theo từ điển (allow/keep cá nhân, `keepVietnameseWords`) nằm trong `isRealSyllable`
/// và nhánh `shouldKeepVietnamese`; công tắc "Cho phép âm tiết ngoài từ điển" do bên gọi xét.
enum UnknownSyllableRules {
  private static let vowels: Set<Character> = ["a", "e", "i", "o", "u", "y"]

  /// `word` (chuỗi đã biến đổi) có phải MỘT âm tiết sạch, đáng xét từ lạ:
  /// - toàn chữ cái, có ít nhất một nguyên âm (`đc`, `đg` → không);
  /// - không camelCase: sau chữ đầu chỉ có chữ thường, hoặc toàn chữ hoa;
  /// - không lặp một chữ ba lần liền (`chưaaa` → không);
  /// - chữ hoa đầu (TitleCase) do người gõ (Shift/CapsLock, `firstLetterAutoCapitalized == false`)
  ///   → không (tên riêng `Krông`); chữ hoa do tự viết hoa đầu câu hoặc VIẾT HOA toàn từ (ALL-CAPS
  ///   ≥ 2 chữ cái như `CUẨ`) vẫn xét.
  static func isCandidate(_ word: String, firstLetterAutoCapitalized: Bool) -> Bool {
    let chars = Array(word.precomposedStringWithCanonicalMapping)
    guard let first = chars.first, chars.allSatisfy(\.isLetter) else { return false }
    let isAllUpper = chars.count > 1 && chars.allSatisfy(\.isUppercase)
    if first.isUppercase, !firstLetterAutoCapitalized, !isAllUpper { return false }
    let tail = chars.dropFirst()
    guard tail.allSatisfy(\.isLowercase) || isAllUpper else { return false }
    guard word.vietnameseFolded.contains(where: { vowels.contains($0) }) else { return false }
    if chars.count >= 3 {
      let lower = chars.map { Character($0.lowercased()) }
      for i in 2..<lower.count where lower[i] == lower[i - 1] && lower[i] == lower[i - 2] {
        return false
      }
    }
    return true
  }
}
