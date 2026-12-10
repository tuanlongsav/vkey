//
//  TypoUndoTracker.swift
//  VKeyCore
//

import Foundation

/// Trạng thái "⌫ hoàn tác tự sửa": lần tự thay vừa xảy ra ở phím Space (sống đúng một
/// phím) và cờ chặn tự sửa lại từ vừa hoàn tác.
public struct TypoUndoTracker {
  /// Lần tự thay vừa xảy ra ở phím Space: ⌫ ngay phím kế tiếp sẽ trả lại chữ cũ.
  /// Sửa ngược thì `shownBefore` / `shownAfter` gồm cả từ trước và dấu cách giữa hai từ.
  public struct Undo: Equatable {
    /// Từ trước đã được sửa ngược theo cụm (`CommitPolicy.retroCorrection`).
    public struct Previous: Equatable {
      /// Chuỗi phím thô của từ trước.
      public let rawKeys: String
      /// Chữ đã sửa (chữ thường) — cho nhật ký.
      public let corrected: String
      /// Từ trước là chữ vkey đã tự sửa ở Space trước: ⌫ chỉ từ chối bước sửa ngược, không từ
      /// chối lần sửa đầu, nên phím thô của nó không vào "Chữ không tự sửa".
      public let autoCorrected: Bool

      public init(rawKeys: String, corrected: String, autoCorrected: Bool = false) {
        self.rawKeys = rawKeys
        self.corrected = corrected
        self.autoCorrected = autoCorrected
      }
    }

    /// Chữ trên màn hình trước khi sửa (không gồm dấu cách cuối).
    public let shownBefore: String
    /// Chuỗi phím thô của từ đang gõ (dựng lại từ này khi hoàn tác).
    public let rawKeys: String
    /// Chữ đã sửa của từ đang gõ (chữ thường) — cho nhật ký.
    public let corrected: String
    /// Chữ đang trên màn hình sau khi sửa (gồm dấu cách đã nuốt).
    public let shownAfter: String
    /// Từ đang gõ có bị đổi không (sửa ngược có thể chỉ đổi từ trước).
    public let currentCorrected: Bool
    /// Từ trước, khi lần thay là sửa ngược.
    public let previous: Previous?
    /// Từ ngữ cảnh liền trái của từ đang gõ tại thời điểm tự sửa (cho hồi tiếp âm khi ⌫).
    public let leftWord: String?
    /// Chữ hiển thị của RIÊNG từ đang gõ trước khi sửa (khác `shownBefore` khi sửa ngược 2 từ).
    public let currentShownBefore: String?

    public init(
      shownBefore: String, rawKeys: String, corrected: String, shownAfter: String,
      currentCorrected: Bool = true, previous: Previous? = nil,
      leftWord: String? = nil, currentShownBefore: String? = nil
    ) {
      self.shownBefore = shownBefore
      self.rawKeys = rawKeys
      self.corrected = corrected
      self.shownAfter = shownAfter
      self.currentCorrected = currentCorrected
      self.previous = previous
      self.leftWord = leftWord
      self.currentShownBefore = currentShownBefore
    }
  }

  /// Lần tự thay đang chờ ⌫ (chỉ sống tới phím kế tiếp).
  public private(set) var pending: Undo?
  /// Từ đang gõ là từ vừa hoàn tác: không tự sửa lại nó.
  public var suppressed = false

  public init() {}

  /// Ghi lần tự thay vừa gửi.
  public mutating func arm(_ undo: Undo) {
    pending = undo
  }

  /// Lấy và xoá trạng thái chờ — gọi đúng một lần ở đầu mỗi phím.
  public mutating func take() -> Undo? {
    defer { pending = nil }
    return pending
  }

  /// Bỏ trạng thái chờ (xuống từ không giữ ngữ cảnh).
  public mutating func cancel() {
    pending = nil
  }
}
