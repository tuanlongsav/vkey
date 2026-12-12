//
//  TypoMissTracker.swift
//  VKeyCore
//

import Foundation

/// Theo dõi người gõ tự sửa một chữ mà vkey không sửa (hoặc sửa sai), để ghi vào sổ lỗi gõ:
///
/// - **Bỏ sót** (`armKept`): chữ hỏng xuống bằng Space mà vkey giữ nguyên → ⌫ xoá (một phần
///   hoặc cả chữ) → gõ lại thành chữ có thật, phím thô cách chuỗi cũ 1–2 phím.
/// - **Sửa sai** (`armUndone`): ⌫ hoàn tác một lần tự sửa → sửa tiếp phím thô → xuống thành chữ
///   có thật KHÁC chữ vkey đã sửa. Gõ lại đúng chữ đã sửa thì lần sửa đó đúng, không ghi; giữ
///   nguyên phím thô là "từ chối" (luật C, `TypoUndoTracker.resolveRejection`), không ghi ở đây.
///
/// `InputProcessor` báo từng phím ⌫ / phím chữ và gọi `resolve` ở phím kết từ kế tiếp (trước
/// `newWord`). Mọi phím khác (click, phím tắt, di chuyển — tức `newWord` không giữ ngữ cảnh)
/// gọi `cancel`. Thuần dữ liệu, không đọc cài đặt.
public struct TypoMissTracker {
  /// Ca đã thành: phím thô (chữ thường) → chữ người gõ thực sự muốn (chữ thường, NFC).
  public enum Outcome: Equatable {
    case missed(rawKeys: String, word: String)
    case wrongCorrection(rawKeys: String, corrected: String, intended: String)
  }

  /// Khoảng cách phím tối đa giữa chuỗi phím cũ và chuỗi gõ lại (Damerau).
  public static let maxKeyDistance = 2

  enum Source: Equatable {
    case kept(shown: String)
    case undone(corrected: String)
  }

  enum Phase: Equatable {
    /// Vừa xuống từ, chưa sửa. `restorable`: ⌫ đầu dựng lại chữ vào bộ đệm; ngược lại đếm
    /// số ⌫ xoá chữ (màn hình đã được thay bằng phím thô, bộ đệm rỗng).
    case afterCommit(restorable: Bool, deleted: Int)
    /// Bộ đệm đang giữ chữ đang sửa / gõ lại.
    case editing
  }

  struct Armed: Equatable {
    let rawKeys: String
    let source: Source
    var phase: Phase
  }

  private(set) var armed: Armed?

  public init() {}

  public var isArmed: Bool { armed != nil }

  /// Chữ hỏng vừa xuống bằng Space, vkey giữ nguyên. `shown`: chữ trên màn hình (không gồm
  /// dấu cách).
  public mutating func armKept(rawKeys: String, shown: String, restorable: Bool) {
    guard !rawKeys.isEmpty, !shown.isEmpty else { armed = nil; return }
    armed = Armed(
      rawKeys: rawKeys, source: .kept(shown: shown),
      phase: .afterCommit(restorable: restorable, deleted: 0))
  }

  /// ⌫ vừa hoàn tác một lần tự sửa; bộ đệm đang giữ lại phím thô `rawKeys`.
  public mutating func armUndone(rawKeys: String, corrected: String) {
    guard !rawKeys.isEmpty, !corrected.isEmpty else { armed = nil; return }
    armed = Armed(rawKeys: rawKeys, source: .undone(corrected: corrected), phase: .editing)
  }

  /// Phím ⌫ đã xử lý: số phím thô trong bộ đệm trước và sau.
  public mutating func backspace(keysBefore: Int, keysAfter: Int) {
    guard var current = armed else { return }
    switch current.phase {
    case .afterCommit(restorable: true, _):
      // ⌫ đầu sau Space phải dựng lại chữ vào bộ đệm.
      guard keysBefore == 0, keysAfter > 0 else { armed = nil; return }
      current.phase = .editing
    case .afterCommit(restorable: false, let deleted):
      guard keysBefore == 0, case .kept(let shown) = current.source,
            deleted + 1 <= shown.count + 1
      else { armed = nil; return }
      current.phase = .afterCommit(restorable: false, deleted: deleted + 1)
    case .editing:
      // ⌫ khi bộ đệm đã rỗng: lùi qua chữ, sang chữ khác.
      guard keysBefore > 0 else { armed = nil; return }
    }
    armed = current
  }

  /// Phím chữ sắp được đẩy vào bộ đệm đang có `keysBefore` phím.
  public mutating func letter(keysBefore: Int) {
    guard var current = armed else { return }
    switch current.phase {
    case .afterCommit(restorable: true, _):
      armed = nil  // gõ tiếp chữ mới, không sửa
    case .afterCommit(restorable: false, let deleted):
      // Phải xoá đúng cả chữ cùng dấu cách rồi mới gõ lại.
      guard keysBefore == 0, case .kept(let shown) = current.source, deleted == shown.count + 1
      else { armed = nil; return }
      current.phase = .editing
      armed = current
    case .editing:
      break
    }
  }

  public mutating func cancel() {
    armed = nil
  }

  /// Gọi ở phím kết từ (trước `newWord`), luôn xoá trạng thái. `rawKeys`: phím thô của chữ
  /// đang xuống; `final`: chữ cuối trên màn hình (sau quyết định ở phím này);
  /// `isRealSyllable` nhận chữ thường NFC.
  public mutating func resolve(
    rawKeys: String, final: String, isRealSyllable: (String) -> Bool
  ) -> Outcome? {
    defer { armed = nil }
    guard let current = armed, current.phase == .editing else { return nil }
    let oldRaw = current.rawKeys.lowercased()
    let newRaw = rawKeys.lowercased()
    let word = final.nfcDictionaryToken
    guard !newRaw.isEmpty, newRaw != oldRaw, !word.isEmpty, !word.contains(" "),
          isRealSyllable(word)
    else { return nil }
    let distance = StringDistance.damerauLevenshtein(oldRaw, newRaw)
    guard (1...Self.maxKeyDistance).contains(distance) else { return nil }
    switch current.source {
    case .kept(let shown):
      guard word != shown.nfcDictionaryToken else { return nil }
      return .missed(rawKeys: oldRaw, word: word)
    case .undone(let corrected):
      let correctedWord = corrected.nfcDictionaryToken
      guard word != correctedWord else { return nil }
      return .wrongCorrection(rawKeys: oldRaw, corrected: correctedWord, intended: word)
    }
  }
}

/// Cặp (phím thô → chữ) người gõ đã xác nhận nhiều lần, không bị hoàn tác (sổ lỗi gõ cá
/// nhân, dựng ở app). `CommitPolicy.evaluate` tin ngay khi chữ đang gõ không có thật.
public struct TrustedTypoPairs: Equatable, Sendable {
  public static let empty = TrustedTypoPairs()

  /// Phím thô chữ thường → chữ (chữ thường, NFC).
  public let pairs: [String: String]

  public init(_ pairs: [String: String] = [:]) {
    self.pairs = pairs
  }

  public var isEmpty: Bool { pairs.isEmpty }

  public func word(forRawKeys raw: String) -> String? {
    pairs.isEmpty ? nil : pairs[raw.lowercased()]
  }
}
