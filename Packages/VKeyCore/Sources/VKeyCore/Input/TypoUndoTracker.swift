//
//  TypoUndoTracker.swift
//  VKeyCore
//

import Foundation

/// Trạng thái "⌫ hoàn tác tự sửa": lần tự thay vừa xảy ra ở phím Space (sống đúng một
/// phím) và cờ chặn tự sửa lại từ vừa hoàn tác.
public struct TypoUndoTracker {
  /// Lần tự thay vừa xảy ra ở phím Space: ⌫ ngay phím kế tiếp sẽ trả lại chữ cũ.
  public struct Undo: Equatable {
    /// Chữ trên màn hình trước khi sửa (không gồm dấu cách).
    public let shownBefore: String
    /// Chuỗi phím thô của từ đó.
    public let rawKeys: String
    /// Chữ đã sửa (chữ thường) — cho nhật ký.
    public let corrected: String
    /// Chữ đang trên màn hình sau khi sửa (gồm dấu cách đã nuốt).
    public let shownAfter: String

    public init(shownBefore: String, rawKeys: String, corrected: String, shownAfter: String) {
      self.shownBefore = shownBefore
      self.rawKeys = rawKeys
      self.corrected = corrected
      self.shownAfter = shownAfter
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
