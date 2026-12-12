//
//  TypoBookModel.swift
//  vkey
//
//  Sổ lỗi gõ cá nhân qua nhiều tuần (`stats/models/typo-book.json`): mỗi cặp phím thô → chữ
//  đếm số lần vkey tự sửa (`applied`), số lần người gõ tự xoá gõ lại thành chữ đó mà vkey bỏ
//  sót (`missed`) và số lần ⌫ hoàn tác lần sửa đó (`undone`). Suy giảm ×0.8 mỗi tuần như
//  `MeaningfulUsageModel`. Cặp có `applied + missed ≥ 3`, có ít nhất một lần bỏ sót và không
//  còn lần hoàn tác nào được tin ngay khi tự sửa (`TrustedTypoPairs`). Chỉ lưu cục bộ.
//

import Foundation
import VKeyCore

struct TypoBookModel: Codable, Equatable {
  static let currentVersion = 1
  static let weeklyDecay = 0.8
  /// Dưới mức này (sau suy giảm) thì một trường về 0; cả ba về 0 thì bỏ mục.
  static let minScore = 0.2
  static let maxEntries = 2000
  /// `applied + missed` tối thiểu để một cặp được tin.
  static let trustThreshold = 3.0

  struct Entry: Codable, Equatable {
    var applied = 0.0
    var missed = 0.0
    var undone = 0.0

    /// Bằng chứng người gõ muốn đúng chữ này.
    var evidence: Double { applied + missed }
    /// Phải có ít nhất một lần bỏ sót (người gõ tự gõ lại thành chữ này): lần tự sửa không bị ⌫
    /// ngay chưa chắc là đúng — người gõ có thể sửa tay muộn —, nên tự sửa suông không đủ tin.
    var isTrusted: Bool {
      evidence >= TypoBookModel.trustThreshold && missed > 0 && undone == 0
    }
  }

  var version = Self.currentVersion
  /// `"<phím thô chữ thường>\t<chữ thường NFC>"` → mục.
  var entries: [String: Entry] = [:]
  /// Tuần (ISO) của lần suy giảm gần nhất.
  var decayedWeekId = ""

  static func key(raw: String, word: String) -> String {
    "\(raw.lowercased())\t\(word.nfcDictionaryToken)"
  }

  static func split(_ key: String) -> (raw: String, word: String)? {
    let parts = key.split(separator: "\t", maxSplits: 1).map(String.init)
    guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else { return nil }
    return (parts[0], parts[1])
  }

  mutating func recordApplied(raw: String, word: String) {
    update(raw: raw, word: word) { $0.applied += 1 }
  }

  mutating func recordMissed(raw: String, word: String) {
    update(raw: raw, word: word) { $0.missed += 1 }
  }

  mutating func recordUndone(raw: String, word: String) {
    update(raw: raw, word: word) { $0.undone += 1 }
  }

  private mutating func update(raw: String, word: String, _ change: (inout Entry) -> Void) {
    guard !raw.isEmpty, !word.isEmpty else { return }
    let key = Self.key(raw: raw, word: word)
    var entry = entries[key] ?? Entry()
    change(&entry)
    entries[key] = entry
    trimIfNeeded()
  }

  mutating func remove(raw: String, word: String) {
    entries.removeValue(forKey: Self.key(raw: raw, word: word))
  }

  /// Suy giảm một lần cho mỗi tuần đã qua kể từ `decayedWeekId` (tối đa 52). Lần đầu chỉ đánh
  /// dấu tuần.
  mutating func decay(toWeek weekId: String) {
    defer { decayedWeekId = weekId }
    guard !decayedWeekId.isEmpty, decayedWeekId != weekId else { return }
    let weeks = max(1, min(52, WeekId.weeksBetween(decayedWeekId, weekId) ?? 1))
    let factor = pow(Self.weeklyDecay, Double(weeks))
    func scaled(_ v: Double) -> Double { let n = v * factor; return n >= Self.minScore ? n : 0 }
    entries = entries.compactMapValues { e in
      let next = Entry(applied: scaled(e.applied), missed: scaled(e.missed), undone: scaled(e.undone))
      return next.applied == 0 && next.missed == 0 && next.undone == 0 ? nil : next
    }
  }

  /// Gộp sổ từ bản sao lưu: lấy giá trị lớn hơn của từng trường.
  mutating func merge(_ other: TypoBookModel) {
    entries.merge(other.entries) { a, b in
      Entry(applied: max(a.applied, b.applied), missed: max(a.missed, b.missed),
            undone: max(a.undone, b.undone))
    }
    trimIfNeeded(force: true)
  }

  /// Lần đầu (chưa có tệp sổ): nạp nhật ký tự sửa tuần hiện tại làm `applied`, mỗi cặp tối đa
  /// dưới ngưỡng tin — số đếm cũ đã trừ lần hoàn tác (mất `undone`), nên phải có thêm một lần
  /// bỏ sót thật mới được tin.
  mutating func seed(fromWeeklyLog log: [String: Int]) {
    for (key, count) in log where count > 0 {
      guard let (raw, word) = Self.split(key) else { continue }
      let k = Self.key(raw: raw, word: word)
      var entry = entries[k] ?? Entry()
      entry.applied = min(entry.applied + Double(count), Self.trustThreshold - 1)
      entries[k] = entry
    }
    trimIfNeeded(force: true)
  }

  /// Cặp được tin. Một chuỗi phím thô có nhiều chữ được tin thì lấy chữ nhiều bằng chứng hơn.
  func trustedPairs() -> TrustedTypoPairs {
    var best: [String: (word: String, evidence: Double)] = [:]
    for (key, entry) in entries where entry.isTrusted {
      guard let (raw, word) = Self.split(key) else { continue }
      if let current = best[raw],
         current.evidence > entry.evidence
           || (current.evidence == entry.evidence && current.word < word) {
        continue
      }
      best[raw] = (word, entry.evidence)
    }
    return TrustedTypoPairs(best.mapValues(\.word))
  }

  /// Mục nhiều dữ liệu nhất trước (bằng chứng + hoàn tác).
  func topEntries(limit: Int) -> [(raw: String, word: String, entry: Entry)] {
    entries.compactMap { key, entry -> (raw: String, word: String, entry: Entry)? in
      guard let (raw, word) = Self.split(key) else { return nil }
      return (raw, word, entry)
    }
    .sorted { a, b in
      let wa = a.entry.evidence + a.entry.undone
      let wb = b.entry.evidence + b.entry.undone
      return wa != wb ? wa > wb : (a.raw, a.word) < (b.raw, b.word)
    }
    .prefix(limit)
    .map { $0 }
  }

  private mutating func trimIfNeeded(force: Bool = false) {
    let limit = force ? Self.maxEntries : Self.maxEntries + Self.maxEntries / 4
    guard entries.count > limit else { return }
    let keep = entries.sorted { a, b in
      let wa = a.value.evidence + a.value.undone
      let wb = b.value.evidence + b.value.undone
      return wa != wb ? wa > wb : a.key < b.key
    }.prefix(Self.maxEntries)
    entries = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
  }
}
