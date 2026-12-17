//
//  UsageStatistics+TypoBook.swift
//  vkey
//
//  Sổ lỗi gõ cá nhân (`TypoBookModel`): ghi ca bỏ sót / sửa sai và cặp được tin cho tự sửa.
//  Lần tự sửa và ⌫ hoàn tác ghi từ `applyCommit`, `recordRetroCorrection`, `recordTypoUndo`.
//

import Defaults
import Foundation
import VKeyCore

extension UsageStatistics {
  struct TypoBookEntry: Equatable, Identifiable {
    let raw: String
    let word: String
    let applied: Int
    let missed: Int
    let undone: Int
    let trusted: Bool
    var id: String { "\(raw)\t\(word)" }
  }

  /// Cặp phím thô → chữ được tin (đã xác nhận ≥ 3 lần, không bị hoàn tác), cho
  /// `TypoCorrector.Lookup`. Chỉ đọc ảnh chụp — an toàn trên luồng event tap. Tắt thống kê
  /// → rỗng.
  func trustedTypoPairs() -> TrustedTypoPairs {
    guard HotPathFlags.current.statisticsEnabled else { return .empty }
    return trustedTyposState.withLock { $0 }
  }

  /// Chạy trên `queue` (hoặc trong `init` / `clearAll` đang giữ `queue`).
  func refreshTrustedTypos() {
    let pairs = typoBook.trustedPairs()
    trustedTyposState.withLock { $0 = pairs }
  }

  /// Người gõ xoá chữ hỏng vkey giữ nguyên rồi gõ lại thành `word` (bỏ sót).
  func recordTypoMissed(raw: String, word: String) {
    guard HotPathFlags.current.statisticsEnabled, !isSecureInput() else { return }
    queue.async { [weak self] in
      guard let self else { return }
      self.rotateIfNeeded()
      if self.typoBook.recordMissed(raw: raw, word: word) {
        self.refreshTrustedTypos()
      }
      self.scheduleFlush()
    }
  }

  /// Người gõ ⌫ hoàn tác lần tự sửa `raw` → `corrected` rồi gõ lại thành chữ khác `intended`:
  /// lần sửa đó sai (hoàn tác) và vkey bỏ sót chữ đúng. Không ghi "Chữ không tự sửa" — người gõ
  /// không giữ phím thô.
  func recordTypoWrongCorrection(raw: String, corrected: String, intended: String) {
    guard HotPathFlags.current.statisticsEnabled, !isSecureInput() else { return }
    queue.async { [weak self] in
      guard let self else { return }
      self.rotateIfNeeded()
      let undoneChanged = self.typoBook.recordUndone(raw: raw, word: corrected)
      let missedChanged = self.typoBook.recordMissed(raw: raw, word: intended)
      if undoneChanged || missedChanged {
        self.refreshTrustedTypos()
      }
      self.scheduleFlush()
    }
  }

  /// Sổ lỗi gõ, nhiều dữ liệu nhất trước (số làm tròn để hiển thị).
  func typoBookEntries(limit: Int = 50) -> [TypoBookEntry] {
    queue.sync {
      rotateIfNeeded()
      return typoBook.topEntries(limit: limit).map { item in
        TypoBookEntry(
          raw: item.raw, word: item.word,
          applied: Int(item.entry.applied.rounded()),
          missed: Int(item.entry.missed.rounded()),
          undone: Int(item.entry.undone.rounded()),
          trusted: item.entry.isTrusted)
      }
    }
  }

  func removeTypoBookEntry(raw: String, word: String) {
    queue.async { [weak self] in
      guard let self else { return }
      let changed = self.typoBook.remove(raw: raw, word: word)
      self.counters.typoCorrectionLog.removeValue(forKey: Self.typoLogKey(raw: raw, corrected: word))
      if changed {
        self.refreshTrustedTypos()
      }
      self.scheduleFlush()
    }
  }

  func typoBookForExport() -> TypoBookModel {
    queue.sync { typoBook }
  }

  /// Khôi phục sổ lỗi gõ từ bản sao lưu (`replace: true` ghi đè; `false` gộp lấy giá trị lớn hơn).
  func restoreTypoBook(_ model: TypoBookModel, replace: Bool = false) {
    queue.sync {
      if replace {
        typoBook = model
        typoBook.trimIfNeeded(force: true)
      } else {
        typoBook.merge(model)
      }
      refreshTrustedTypos()
      flushNow()
    }
  }
}
