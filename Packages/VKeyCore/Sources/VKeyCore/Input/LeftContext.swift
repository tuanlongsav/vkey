//
//  LeftContext.swift
//  VKeyCore
//

import Foundation

/// Ngữ cảnh bên trái cho tự sửa: tối đa 3 từ tiếng Việt vừa xuống bằng Space (cũ → mới,
/// chữ thường, NFC), đúng chữ cuối cùng trên màn hình. Bên gọi xoá khi gặp dấu câu,
/// Enter/Tab, phím di chuyển, ⌫ lùi qua ranh giới từ, phím tắt, click chuột / đổi app.
///
/// Khi từ vừa xuống KHÔNG phải âm tiết có thật, ngữ cảnh bị cắt nhưng từ đó được giữ lại
/// (`previous`) cho đúng một từ kế tiếp: nếu từ kế tiếp ghép được cụm với một cách sửa của
/// nó, bên gọi sửa ngược cả hai (`CommitPolicy.retroCorrection`).
public struct LeftContext: Equatable {
  /// Đủ cho cụm dài nhất 4 âm tiết (3 từ trước + từ đang gõ), xem `PhraseSegmenter`.
  public static let maxWords = PhraseSegmenter.maxPhraseLength - 1

  /// Từ vừa xuống bằng Space mà không phải âm tiết có thật — ứng viên sửa ngược.
  public struct PreviousWord: Equatable {
    /// Chuỗi phím thô của từ đó.
    public let rawKeys: String
    /// Chữ đang trên màn hình (không gồm dấu cách sau nó).
    public let shown: String
    /// Chữ hoa đầu do tự viết hoa đầu câu (không phải người gõ).
    public let firstLetterAutoCapitalized: Bool
    /// App nhận từ đó; sửa ngược chỉ khi từ kế tiếp gõ cùng app.
    public let appBundleId: String
    /// `shown` là chữ vkey vừa TỰ SỬA từ phím thô (lúc chưa biết từ sau): được xét lại theo từ
    /// sau dù `shown` là âm tiết có thật (`daa` → "da", rồi `toocj` → "dân tộc").
    public let autoCorrected: Bool
    /// Ngữ cảnh trái ngay trước từ đó (cũ → mới), `LeftContext` điền khi giữ lại.
    public fileprivate(set) var contextBefore: [String] = []

    public init(
      rawKeys: String, shown: String, firstLetterAutoCapitalized: Bool, appBundleId: String,
      autoCorrected: Bool = false
    ) {
      self.rawKeys = rawKeys
      self.shown = shown
      self.firstLetterAutoCapitalized = firstLetterAutoCapitalized
      self.appBundleId = appBundleId
      self.autoCorrected = autoCorrected
    }
  }

  public private(set) var words: [String] = []
  /// Từ trước không có thật, còn sửa ngược được (chỉ sống tới lần `push` kế tiếp).
  public private(set) var previous: PreviousWord?

  public init() {}

  public mutating func removeAll() {
    words.removeAll()
    previous = nil
  }

  /// Thêm từ vừa xuống. `nil` (đã trả phím thô), rỗng, hoặc không phải âm tiết của từ
  /// điển tự sửa (`isSyllable`, nhận khoá `nfcDictionaryToken`) thì cắt ngữ cảnh; khi đó
  /// `brokenWord` (nếu có) được giữ làm `previous`, kèm ngữ cảnh trước nó. Từ do vkey vừa tự
  /// sửa (`brokenWord.autoCorrected`) vào ngữ cảnh như thường VÀ được giữ làm `previous`.
  public mutating func push(
    _ word: String?,
    brokenWord: PreviousWord? = nil,
    isSyllable: (String) -> Bool
  ) {
    let before = words
    previous = nil
    guard let word, case let token = word.nfcDictionaryToken, !token.isEmpty, isSyllable(token) else {
      words.removeAll()
      if var brokenWord {
        brokenWord.contextBefore = before
        previous = brokenWord
      }
      return
    }
    words.append(token)
    if words.count > Self.maxWords { words.removeFirst(words.count - Self.maxWords) }
    if var brokenWord, brokenWord.autoCorrected {
      brokenWord.contextBefore = before
      previous = brokenWord
    }
  }

  /// Đã sửa ngược `previous` thành `corrected`: ngữ cảnh trở lại [ngữ cảnh trước nó +
  /// `corrected`]. Bên gọi `push` từ kế tiếp ngay sau.
  public mutating func replacePrevious(with corrected: String) {
    guard let previous else { return }
    words = Array((previous.contextBefore + [corrected.nfcDictionaryToken]).suffix(Self.maxWords))
    self.previous = nil
  }
}
