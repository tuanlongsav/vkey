//
//  MeaningfulUsageModel.swift
//  vkey
//
//  Thống kê TỪ / CỤM CÓ NGHĨA người dùng hay gõ, qua nhiều tuần: âm tiết và cụm 2–3 âm
//  tiết liên tiếp mà MỌI âm tiết có trong từ điển tự sửa (không dùng từ điển cá nhân).
//  Điểm suy giảm ×0.8 mỗi tuần nên thói quen cũ phai dần. Dùng cho xếp hạng tự sửa
//  (`PersonalUsage`) và mục "Cụm từ bạn hay dùng" ở tab Thống kê. Chỉ lưu cục bộ.
//

import Foundation

struct MeaningfulUsageModel: Codable, Equatable {
  static let currentVersion = 1
  static let weeklyDecay = 0.8
  /// Dưới mức này thì bỏ (sau suy giảm).
  static let minScore = 0.2
  static let maxWords = 3000
  static let maxPhrases = 6000

  var version = Self.currentVersion
  /// Âm tiết (chữ thường, NFC) → điểm.
  var words: [String: Double] = [:]
  /// Cụm 2–3 âm tiết cách nhau một dấu cách → điểm.
  var phrases: [String: Double] = [:]
  /// Tuần (ISO, "2026-W49") của lần suy giảm gần nhất.
  var decayedWeekId = ""

  /// Ghi một âm tiết vừa xuống. `recent`: tối đa 2 âm tiết có nghĩa ngay trước nó (cũ → mới),
  /// được cập nhật tại chỗ. Âm tiết không có trong từ điển (`isMeaningful` sai) cắt chuỗi.
  mutating func record(_ token: String, recent: inout [String], isMeaningful: (String) -> Bool) {
    let word = Self.normalize(token)
    guard !word.isEmpty, !word.contains(" "), isMeaningful(word) else {
      recent.removeAll()
      return
    }
    words[word, default: 0] += 1
    if let prev = recent.last {
      phrases["\(prev) \(word)", default: 0] += 1
      if recent.count == 2 {
        phrases["\(recent[0]) \(prev) \(word)", default: 0] += 1
      }
    }
    recent.append(word)
    if recent.count > 2 { recent.removeFirst(recent.count - 2) }
    trimIfNeeded()
  }

  /// Suy giảm một lần cho mỗi tuần đã qua kể từ `decayedWeekId` (tối đa 52). Lần đầu chỉ
  /// đánh dấu tuần, không suy giảm.
  mutating func decay(toWeek weekId: String) {
    defer { decayedWeekId = weekId }
    guard !decayedWeekId.isEmpty, decayedWeekId != weekId else { return }
    let weeks = max(1, min(52, Self.weeksBetween(decayedWeekId, weekId) ?? 1))
    let factor = pow(Self.weeklyDecay, Double(weeks))
    words = words.compactMapValues { v in let n = v * factor; return n >= Self.minScore ? n : nil }
    phrases = phrases.compactMapValues { v in let n = v * factor; return n >= Self.minScore ? n : nil }
  }

  /// Gộp mô hình từ bản sao lưu: lấy điểm lớn hơn cho từng mục.
  mutating func merge(_ other: MeaningfulUsageModel) {
    words.merge(other.words) { max($0, $1) }
    phrases.merge(other.phrases) { max($0, $1) }
    trimIfNeeded(force: true)
  }

  mutating func remove(_ entry: String) {
    let key = entry.split(separator: " ").map { Self.normalize(String($0)) }.joined(separator: " ")
    if key.contains(" ") {
      phrases.removeValue(forKey: key)
    } else {
      words.removeValue(forKey: key)
      phrases = phrases.filter { !$0.key.split(separator: " ").contains(Substring(key)) }
    }
  }

  /// Ảnh chụp số nguyên cho `TypoCorrector`.
  func personalUsage() -> PersonalUsage {
    PersonalUsage(
      words: words.compactMapValues { $0 >= 1 ? Int($0.rounded()) : nil },
      phrases: phrases.compactMapValues { $0 >= 1 ? Int($0.rounded()) : nil })
  }

  /// Cụm có điểm ≥ `minScore`, giảm dần.
  func topPhrases(minScore: Double = 2, limit: Int = 50) -> [(phrase: String, score: Double)] {
    phrases.filter { $0.value >= minScore }
      .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
      .prefix(limit)
      .map { ($0.key, $0.value) }
  }

  private mutating func trimIfNeeded(force: Bool = false) {
    func trim(_ dict: inout [String: Double], max: Int) {
      guard force ? dict.count > max : dict.count > max + max / 4 else { return }
      let keep = dict.sorted { $0.value > $1.value }.prefix(max)
      dict = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
    }
    trim(&words, max: Self.maxWords)
    trim(&phrases, max: Self.maxPhrases)
  }

  static func normalize(_ s: String) -> String {
    s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
      .precomposedStringWithCanonicalMapping
  }

  /// Số tuần ISO giữa hai mã "YYYY-Www" (b sau a); `nil` nếu không đọc được.
  static func weeksBetween(_ a: String, _ b: String) -> Int? {
    func date(_ id: String) -> Date? {
      let parts = id.split(separator: "-")
      guard parts.count == 2, let year = Int(parts[0]),
            parts[1].hasPrefix("W"), let week = Int(parts[1].dropFirst()) else { return nil }
      var c = DateComponents()
      c.yearForWeekOfYear = year
      c.weekOfYear = week
      c.weekday = 2
      return Calendar(identifier: .iso8601).date(from: c)
    }
    guard let da = date(a), let db = date(b) else { return nil }
    let days = Calendar(identifier: .iso8601).dateComponents([.day], from: da, to: db).day ?? 0
    return days / 7
  }
}
