//
//  MeaningfulUsageModel.swift
//  vkey
//
//  Thống kê TỪ / CỤM CÓ NGHĨA người dùng hay gõ, qua nhiều tuần:
//  - Ghi từ theo từ điển chuẩn (`isMeaningful`, không dùng từ điển cá nhân).
//  - Phân đoạn mệnh đề bằng quy hoạch động (`PhraseSegmenter.segments`) trước khi ghi cụm:
//    chỉ cộng điểm cho các cụm rơi đúng ranh giới từ ghép / collocation từ điển (2–4 âm tiết)
//    và cặp 2 thực từ liền nhau (OOV cá nhân), loại sạch cặp xuyên biên từ (`giỏi môn`,
//    `phố hà`) và mảnh hư từ treo (`của các`, `tôi đã`, `là một`, `và có`).
//  - Hồi tiếp âm khi người dùng bấm ⌫ hoàn tác tự sửa: giảm nhẹ cụm bị từ chối (×0.7) và
//    tăng bằng chứng cho cụm người dùng thực sự muốn gõ.
//  - Điểm suy giảm ×0.8 mỗi tuần nên thói quen cũ phai dần. Chỉ lưu cục bộ.
//

import Foundation
import VKeyCore

struct MeaningfulUsageModel: Codable, Equatable {
  static let currentVersion = 1
  static let weeklyDecay = 0.8
  /// Hệ số suy giảm khi người dùng bấm ⌫ từ chối một lần tự sửa dựa trên cụm thói quen.
  static let undoDampening = 0.7
  /// Dưới mức này thì bỏ (sau suy giảm).
  static let minScore = 0.2
  static let maxWords = 3000
  static let maxPhrases = 6000

  /// Hư từ biên rút từ `UD_Vietnamese-VTB` (ADP, CCONJ, SCONJ, DET, AUX, PART):
  /// không ghép thành cụm OOV ngoài từ điển và không dùng cụm toàn hư từ làm hiển thị chính.
  static let boundaryFunctionWords: Set<String> = [
    "bằng", "bị", "bởi", "các", "chỉ", "cho", "có", "của", "cũng", "do",
    "dưới", "đã", "đang", "đây", "để", "đến", "đó", "được", "ấy", "hay",
    "hoặc", "khi", "là", "lại", "mà", "mấy", "mỗi", "mọi", "một", "này",
    "nên", "nếu", "như", "nhưng", "những", "ở", "quá", "rằng", "rất", "rồi",
    "sẽ", "tại", "theo", "thì", "trên", "trong", "từ", "từng", "và", "vài",
    "vào", "vẫn", "vậy", "về", "vì", "với",
  ]

  /// `true` nếu mọi âm tiết trong `phrase` đều là hư từ (`là một`, `của các`, `đã bị`…).
  static func isPureFunctionPhrase(_ phrase: String) -> Bool {
    let parts = phrase.split(separator: " ")
    return !parts.isEmpty && parts.allSatisfy { boundaryFunctionWords.contains(String($0)) }
  }

  /// `true` nếu `phrase` là cụm thực từ sạch (không mở/kết bằng hư từ treo).
  static func isContentPhrase(_ phrase: String) -> Bool {
    let parts = phrase.split(separator: " ")
    guard let first = parts.first, let last = parts.last, parts.count >= 2 else { return false }
    return !boundaryFunctionWords.contains(String(first))
      && !boundaryFunctionWords.contains(String(last))
  }

  var version = Self.currentVersion
  /// Âm tiết (chữ thường, NFC) → điểm.
  var words: [String: Double] = [:]
  /// Cụm 2–4 âm tiết cách nhau một dấu cách → điểm.
  var phrases: [String: Double] = [:]
  /// Tuần (ISO, "2026-W49") của lần suy giảm gần nhất.
  var decayedWeekId = ""

  /// Ghi một âm tiết đơn có nghĩa; trả về âm tiết đã chuẩn hoá nếu hợp lệ, `nil` nếu không.
  @discardableResult
  mutating func recordWord(_ token: String, isMeaningful: (String) -> Bool) -> String? {
    let word = token.nfcDictionaryToken
    guard !word.isEmpty, !word.contains(" "), isMeaningful(word) else { return nil }
    words[word, default: 0] += 1
    trimIfNeeded()
    return word
  }

  /// Phân đoạn cả một mệnh đề gồm các âm tiết có nghĩa bằng `PhraseSegmenter.segments` và chỉ
  /// ghi nhận cụm rơi đúng ranh giới ngữ nghĩa:
  /// - Đoạn 2–4 âm tiết trong từ điển (`seg.count >= 2`): ghi đoạn đầy đủ; với đoạn 3–4 âm tiết,
  ///   cũng ghi các cụm con 2 âm tiết có trong từ điển và không phải thuần hư từ (vd `học sinh`
  ///   trong `học sinh giỏi`, không đếm chồng khi tự sửa vì `TypoCorrector` lấy `max`).
  /// - Hai đoạn 1 âm tiết đứng liền nhau: chỉ ghi cặp OOV cá nhân nếu CẢ HAI không phải hư từ
  ///   biên (vd `tương tựu` hoặc thuật ngữ riêng được học, còn `tôi đã` / `của các` bị loại).
  mutating func recordClause(_ clause: [String], phraseFrequency: ([String]) -> Int) {
    guard clause.count >= 2 else { return }
    let segments = PhraseSegmenter.segments(clause, phraseFrequency: phraseFrequency)
    recordSegments(segments, phraseFrequency: phraseFrequency)
    trimIfNeeded()
  }

  /// Ghi phần đầu của một mệnh đề quá dài (`clause.count >= maxBufferedWords`), giữ lại phần
  /// đuôi đủ dài (≥ `PhraseSegmenter.maxPhraseLength - 1` = 3 âm tiết và không cắt đôi cặp
  /// 1 âm tiết liền nhau) để không làm gãy cụm 4 âm tiết hoặc cặp OOV đang gõ dở.
  mutating func recordClausePrefix(
    _ clause: inout [String],
    maxBufferedWords: Int = 12,
    phraseFrequency: ([String]) -> Int
  ) {
    guard clause.count >= maxBufferedWords else { return }
    let segments = PhraseSegmenter.segments(clause, phraseFrequency: phraseFrequency)
    guard segments.count > 2 else { return }

    let minTailSyllables = PhraseSegmenter.maxPhraseLength - 1
    var split = segments.count
    var tailSyllables = 0
    while split > 0 && (tailSyllables < minTailSyllables || segments.count - split < 2) {
      split -= 1
      tailSyllables += segments[split].count
    }
    // Tránh cắt ngay giữa hai đoạn đơn lẻ liên tiếp (sẽ làm rơi cặp OOV thực từ tại vết cắt).
    while split > 0 && segments[split - 1].count == 1 && segments[split].count == 1 {
      split -= 1
    }
    guard split > 0 else { return }

    recordSegments(Array(segments.prefix(split)), phraseFrequency: phraseFrequency)
    clause = segments[split...].flatMap { $0 }
    trimIfNeeded()
  }

  private mutating func recordSegments(
    _ segments: [[String]],
    phraseFrequency: ([String]) -> Int
  ) {
    for (idx, seg) in segments.enumerated() {
      if seg.count >= 2 {
        let joined = seg.joined(separator: " ")
        phrases[joined, default: 0] += 1
        if seg.count >= 3 {
          for i in 0...(seg.count - 2) {
            let sub = Array(seg[i..<(i + 2)])
            if phraseFrequency(sub) > 0 {
              let subKey = sub.joined(separator: " ")
              if !Self.isPureFunctionPhrase(subKey) {
                phrases[subKey, default: 0] += 1
              }
            }
          }
        }
      } else if seg.count == 1, idx > 0, segments[idx - 1].count == 1 {
        let left = segments[idx - 1][0]
        let right = seg[0]
        if !Self.boundaryFunctionWords.contains(left),
           !Self.boundaryFunctionWords.contains(right)
        {
          phrases["\(left) \(right)", default: 0] += 1
        }
      }
    }
  }

  /// Hồi tiếp âm khi người dùng bấm ⌫ hoàn tác ngay sau một lần tự sửa (cả sửa 1 từ lẫn sửa
  /// ngược 2 từ): giảm nhẹ cụm `rejectedPhrase` (× `undoDampening`) theo khoá bất biến vị trí
  /// dấu thanh, và nếu `intendedPhrase` có mọi âm tiết đều có nghĩa (khác `rejectedPhrase`),
  /// cộng +1 để bảo vệ cách gõ chủ ý của người dùng.
  mutating func recordCorrectionRejected(
    rejectedPhrase: [String]?,
    intendedPhrase: [String]? = nil,
    isMeaningful: (String) -> Bool
  ) {
    if let rawRejected = rejectedPhrase {
      let parts = rawRejected.map { $0.nfcDictionaryToken }.filter { !$0.isEmpty && !$0.contains(" ") }
      if parts.count >= 2 {
        let rejectedCanon = VietnameseSyllableKey.phraseLookupKey(parts)
        var updated = phrases
        for (key, score) in phrases where VietnameseSyllableKey.phraseLookupKey(from: key) == rejectedCanon {
          let next = score * Self.undoDampening
          updated[key] = next >= Self.minScore ? next : nil
        }
        phrases = updated
      }
    }

    if let rawIntended = intendedPhrase {
      let parts = rawIntended.map { $0.nfcDictionaryToken }.filter { !$0.isEmpty && !$0.contains(" ") }
      if parts.count >= 2, parts.allSatisfy(isMeaningful) {
        let intendedCanon = VietnameseSyllableKey.phraseLookupKey(parts)
        let rejectedCanon = rejectedPhrase.map {
          VietnameseSyllableKey.phraseLookupKey($0.map { $0.nfcDictionaryToken })
        }
        if intendedCanon != rejectedCanon {
          phrases[parts.joined(separator: " "), default: 0] += 1
          trimIfNeeded()
        }
      }
    }
  }

  /// Tiện ích 2 từ gọn cho unit test cũ.
  mutating func recordCorrectionRejected(
    leftWord: String?,
    shownBefore: String?,
    corrected: String,
    isMeaningful: (String) -> Bool
  ) {
    guard let leftWord else { return }
    let intended = shownBefore.map { [leftWord, $0] }
    recordCorrectionRejected(
      rejectedPhrase: [leftWord, corrected],
      intendedPhrase: intended,
      isMeaningful: isMeaningful
    )
  }

  /// Giao diện trượt tương thích cho test đơn vị nhẹ (không truyền `phraseFrequency`).
  mutating func record(
    _ token: String,
    recent: inout [String],
    isMeaningful: (String) -> Bool,
    isDictionaryPhrase: ([String]) -> Bool = { _ in false }
  ) {
    let word = token.nfcDictionaryToken
    guard !word.isEmpty, !word.contains(" "), isMeaningful(word) else {
      recent.removeAll()
      return
    }
    words[word, default: 0] += 1
    if let prev = recent.last {
      phrases["\(prev) \(word)", default: 0] += 1
      if recent.count >= 2 {
        let prev2 = recent[recent.count - 2]
        phrases["\(prev2) \(prev) \(word)", default: 0] += 1
      }
      if recent.count == 3 {
        let quad = [recent[0], recent[1], recent[2], word]
        if isDictionaryPhrase(quad) {
          phrases[quad.joined(separator: " "), default: 0] += 1
        }
      }
    }
    recent.append(word)
    if recent.count > 3 { recent.removeFirst(recent.count - 3) }
    trimIfNeeded()
  }

  /// Suy giảm một lần cho mỗi tuần đã qua kể từ `decayedWeekId` (tối đa 52). Lần đầu chỉ
  /// đánh dấu tuần, không suy giảm. Khi đồng hồ hệ thống lùi (`weeksBetween <= 0`), giữ nguyên
  /// điểm và không lùi `decayedWeekId`.
  mutating func decay(toWeek weekId: String) {
    if decayedWeekId.isEmpty {
      decayedWeekId = weekId
      return
    }
    guard decayedWeekId != weekId else { return }
    guard let diff = WeekId.weeksBetween(decayedWeekId, weekId) else {
      if WeekId.isValid(weekId) { decayedWeekId = weekId }
      return
    }
    guard diff > 0 else { return }
    let weeks = min(52, diff)
    let factor = pow(Self.weeklyDecay, Double(weeks))
    words = words.compactMapValues { v in let n = v * factor; return n >= Self.minScore ? n : nil }
    phrases = phrases.compactMapValues { v in let n = v * factor; return n >= Self.minScore ? n : nil }
    decayedWeekId = weekId
  }

  /// Gộp mô hình từ bản sao lưu: lấy điểm lớn hơn cho từng mục.
  mutating func merge(_ other: MeaningfulUsageModel) {
    words.merge(other.words) { max($0, $1) }
    phrases.merge(other.phrases) { max($0, $1) }
    trimIfNeeded(force: true)
  }

  mutating func remove(_ entry: String) {
    let parts = entry.split(separator: " ").map { String($0).nfcDictionaryToken }.filter { !$0.isEmpty }
    guard !parts.isEmpty else { return }
    let key = parts.joined(separator: " ")
    if parts.count > 1 {
      let targetCanonical = VietnameseSyllableKey.phraseLookupKey(parts)
      phrases.removeValue(forKey: key)
      phrases = phrases.filter { VietnameseSyllableKey.phraseLookupKey(from: $0.key) != targetCanonical }
    } else {
      let targetCanonical = VietnameseSyllableKey.lookupKey(key)
      words.removeValue(forKey: key)
      words = words.filter { VietnameseSyllableKey.lookupKey($0.key) != targetCanonical }
      phrases = phrases.filter { pair in
        !pair.key.split(separator: " ").contains { VietnameseSyllableKey.lookupKey(String($0)) == targetCanonical }
      }
    }
  }

  /// Ảnh chụp số nguyên cho `TypoCorrector`.
  func personalUsage() -> PersonalUsage {
    PersonalUsage(
      words: words.compactMapValues { $0 >= 1 ? Int($0.rounded()) : nil },
      phrases: phrases.compactMapValues { $0 >= 1 ? Int($0.rounded()) : nil })
  }

  /// Cụm có điểm ≥ `minScore`, giảm dần. Mặc định ẩn các cụm toàn hư từ (`là một`, `của các`…)
  /// để tab Thống kê hiển thị đúng từ/cụm mang nghĩa.
  func topPhrases(
    minScore: Double = 2,
    limit: Int = 50,
    excludePureFunction: Bool = true
  ) -> [(phrase: String, score: Double)] {
    phrases.filter { pair in
      pair.value >= minScore && (!excludePureFunction || !Self.isPureFunctionPhrase(pair.key))
    }
      .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
      .prefix(limit)
      .map { ($0.key, $0.value) }
  }

  mutating func trimIfNeeded(force: Bool = false) {
    words.trimTop(to: Self.maxWords, force: force) { $0.value > $1.value }
    // Ưu tiên giữ cụm thực từ có nghĩa cao hơn cụm hư từ khi vượt trần bộ nhớ.
    // Tiền tính trọng số O(N) một lần thay vì gọi `isContentPhrase` lặp trong comparator O(N log N).
    let threshold = force ? Self.maxPhrases : Self.maxPhrases + Self.maxPhrases / 4
    guard phrases.count > threshold else { return }
    var scored: [(key: String, value: Double, weight: Double)] = []
    scored.reserveCapacity(phrases.count)
    for (k, v) in phrases {
      let w = v * (Self.isContentPhrase(k) ? 1.15 : 1.0)
      scored.append((k, v, w))
    }
    scored.sort { a, b in
      a.weight != b.weight ? a.weight > b.weight : a.key < b.key
    }
    var next: [String: Double] = [:]
    next.reserveCapacity(Self.maxPhrases)
    for item in scored.prefix(Self.maxPhrases) {
      next[item.key] = item.value
    }
    phrases = next
  }
}
