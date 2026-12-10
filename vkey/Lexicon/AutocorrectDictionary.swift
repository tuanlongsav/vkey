//
//  AutocorrectDictionary.swift
//  vkey
//
//  Từ điển TỰ SỬA nhúng trong app (dựng bằng `Tools/build_autocorrect_dict.py` →
//  `Tools/count_phrase_freq.py --update-syllables` → `Tools/mine_collocations.py`):
//  tần suất âm tiết (`Resources/autocorrect-syllables.tsv`, Zipf × 100 theo wordfreq +
//  bổ cứu Wikipedia tiếng Việt lọc bot) và từ ghép / thành ngữ / collocation 2–4 âm tiết
//  kèm tần suất (`Resources/autocorrect-phrases.txt`, `cụm<TAB>Zipf × 100`; tổng hợp từ
//  underthesea, Kaikki Wiktionary vi/en, UD_Vietnamese-VTB và khai phá cụm từ Wikipedia
//  tiếng Việt lọc bot, CC BY-SA 4.0). Dòng cũ không có cột tần suất vẫn đọc được.
//  Chỉ phục vụ xếp hạng ứng viên của `TypoCorrector`; tách hẳn khỏi từ điển cá nhân.
//

import Foundation
import os
import VKeyCore

final class AutocorrectDictionary {
  static let shared = AutocorrectDictionary()

  /// Bảng tra bất biến bọc trong lớp tham chiếu để một lần lấy dưới khoá chỉ tăng
  /// 1 refcount (thay vì sao chép 3 cấu trúc CoW) và dùng chung `Tables.empty`.
  private final class Tables: @unchecked Sendable {
    /// Khoá chuẩn không phụ thuộc vị trí dấu thanh (`VietnameseSyllableKey.lookupKey`) → Zipf × 100.
    /// Gộp biến thể dấu cũ/mới (`hòa` ≡ `hoà`, `tụy` ≡ `tuỵ`) lấy tần suất lớn hơn.
    let frequency: [String: Int]
    /// Khoá = các âm tiết chuẩn hoá nối bằng dấu cách (2–4 âm tiết); giá trị = Zipf × 100 (> 0).
    let phrases: [String: Int]
    /// Mọi tiền tố thực sự (1…n−1 âm tiết) của mỗi cụm, nối bằng dấu cách.
    let prefixes: Set<String>
    /// Cặp âm tiết liền nhau trên Wikipedia (`Resources/autocorrect-bigrams.bin`).
    let bigrams: BigramTable

    static let empty = Tables(frequency: [:], phrases: [:], prefixes: [], bigrams: .empty)

    init(frequency: [String: Int], phrases: [String: Int], prefixes: Set<String>, bigrams: BigramTable) {
      self.frequency = frequency
      self.phrases = phrases
      self.prefixes = prefixes
      self.bigrams = bigrams
    }
  }

  private struct LoadState {
    var tables: Tables?
    var loadStarted = false
  }

  /// Độ dài (âm tiết) của cụm được nhận.
  static let phraseSyllableRange = 2...4
  /// Tần suất gán cho dòng cụm không có cột tần suất (cùng mức sàn của âm tiết).
  static let defaultPhraseFrequency = 100

  /// Bảo vệ `tables` / `loadStarted` (giữ rất ngắn — luồng event tap đọc qua đây).
  private let state = OSAllocatedUnfairLock(initialState: LoadState())
  /// Tuần tự hoá việc phân tích tệp (chậm), tách khỏi `state`.
  private let parseLock = NSLock()
  private let loader: () -> Tables

  /// Nạp từ bundle app (mặc định).
  convenience init() {
    self.init(syllableTSV: Bundle.textResource("autocorrect-syllables", withExtension: "tsv") ?? "",
              phraseText: Bundle.textResource("autocorrect-phrases", withExtension: "txt") ?? "",
              bigramData: Bundle.dataResource("autocorrect-bigrams", withExtension: "bin"))
  }

  /// Khoá tạm 16 byte lưu trực tiếp tối đa 15 byte UTF-8 thô + độ dài, dùng riêng trong
  /// `loader()` để cache `rawWord → lookupKey` bằng so sánh 2 thanh ghi `UInt64` (tránh băm
  /// chuẩn hoá Unicode trên ~185k âm tiết khi nạp tệp cụm).
  private struct SmallUTF8Key: Hashable {
    let lo: UInt64
    let hi: UInt64

    @inline(__always)
    init?(bytes: UnsafeBufferPointer<UInt8>, start: Int, end: Int) {
      let len = end - start
      guard len > 0, len <= 15 else { return nil }
      var lo: UInt64 = 0
      var hi: UInt64 = UInt64(len) << 56
      var i = 0
      while i < len {
        let b = UInt64(bytes[start &+ i])
        if i < 8 {
          lo |= b << (i &* 8)
        } else {
          hi |= b << ((i &- 8) &* 8)
        }
        i &+= 1
      }
      self.lo = lo
      self.hi = hi
    }
  }

  /// Nạp từ nội dung tệp cho sẵn (test). Nội dung chỉ được phân tích ở lần tra đầu tiên.
  init(
    syllableTSV: @escaping @autoclosure () -> String,
    phraseText: @escaping @autoclosure () -> String,
    bigramData: @escaping @autoclosure () -> Data? = nil
  ) {
    loader = {
      let bigrams = bigramData().flatMap { BigramTable(data: $0) } ?? .empty
      var sylRaw = syllableTSV()
      var phrRaw = phraseText()

      var frequency: [String: Int] = [:]
      var keyCache: [SmallUTF8Key: String] = [:]
      if !sylRaw.isEmpty {
        let estSyl = min(16_000, max(16, sylRaw.utf8.count / 9))
        frequency.reserveCapacity(estSyl)
        keyCache.reserveCapacity(estSyl)
      }

      // Quét trực tiếp trên byte UTF-8 (`0x0A` LF, `0x0D` CR, `0x09` TAB, `0x20` SPACE):
      // tách đúng cả LF lẫn CRLF (không bị Swift gộp `\r\n` thành 1 grapheme cluster)
      // và bỏ hoàn toàn phân tích grapheme cluster + mảng `[Substring]` trung gian.
      sylRaw.withUTF8 { buf in
        let count = buf.count
        var lineStart = 0
        while lineStart < count {
          var pos = lineStart
          while pos < count && buf[pos] != 0x0A { pos &+= 1 }
          var lineEnd = pos
          if lineEnd > lineStart && buf[lineEnd &- 1] == 0x0D { lineEnd &-= 1 }

          if lineEnd > lineStart {
            var tab = lineStart
            while tab < lineEnd && buf[tab] != 0x09 { tab &+= 1 }
            if tab < lineEnd,
               let value = Self.parseInt(buf, start: tab &+ 1, end: lineEnd, positiveOnly: false) {
              let key = Self.lookupCached(buf, start: lineStart, end: tab, cache: &keyCache)
              if !key.isEmpty {
                if let existing = frequency[key] {
                  if value > existing { frequency[key] = value }
                } else {
                  frequency[key] = value
                }
              }
            }
          }
          lineStart = pos &+ 1
        }
      }

      var phrases: [String: Int] = [:]
      var prefixes: Set<String> = []
      if !phrRaw.isEmpty {
        phrases.reserveCapacity(min(100_000, max(16, phrRaw.utf8.count / 16)))
        prefixes.reserveCapacity(min(70_000, max(16, phrRaw.utf8.count / 28)))
        if keyCache.isEmpty {
          keyCache.reserveCapacity(min(12_000, max(16, phrRaw.utf8.count / 120)))
        }
      }

      var words: [String] = []
      words.reserveCapacity(AutocorrectDictionary.phraseSyllableRange.upperBound + 1)

      phrRaw.withUTF8 { buf in
        let count = buf.count
        var lineStart = 0
        while lineStart < count {
          var pos = lineStart
          while pos < count && buf[pos] != 0x0A { pos &+= 1 }
          var lineEnd = pos
          if lineEnd > lineStart && buf[lineEnd &- 1] == 0x0D { lineEnd &-= 1 }

          if lineEnd > lineStart {
            var tab = lineStart
            while tab < lineEnd && buf[tab] != 0x09 { tab &+= 1 }
            let phraseEnd: Int
            var value = AutocorrectDictionary.defaultPhraseFrequency
            if tab < lineEnd {
              phraseEnd = tab
              if let n = Self.parseInt(buf, start: tab &+ 1, end: lineEnd, positiveOnly: true) {
                value = n
              }
            } else {
              phraseEnd = lineEnd
            }

            words.removeAll(keepingCapacity: true)
            var i = lineStart
            while i < phraseEnd {
              while i < phraseEnd && buf[i] == 0x20 { i &+= 1 }
              if i >= phraseEnd { break }
              let wordStart = i
              while i < phraseEnd && buf[i] != 0x20 { i &+= 1 }
              let key = Self.lookupCached(buf, start: wordStart, end: i, cache: &keyCache)
              if !key.isEmpty {
                words.append(key)
                if words.count > AutocorrectDictionary.phraseSyllableRange.upperBound {
                  break
                }
              }
            }

            if AutocorrectDictionary.phraseSyllableRange.contains(words.count) {
              // Không gọi `reserveCapacity` trên `phraseKey` để giữ nguyên SSO nội tuyến (≤ 15 byte)
              // cho toàn bộ tiền tố 1 âm tiết và phần lớn cụm 2 âm tiết (tránh cấp phát heap).
              let first = words[0]
              prefixes.insert(first)
              var phraseKey = first
              for idx in 1..<words.count {
                phraseKey.append(" ")
                phraseKey.append(words[idx])
                if idx < words.count &- 1 {
                  prefixes.insert(phraseKey)
                }
              }
              if let existing = phrases[phraseKey] {
                if value > existing { phrases[phraseKey] = value }
              } else {
                phrases[phraseKey] = value
              }
            }
          }
          lineStart = pos &+ 1
        }
      }

      return Tables(frequency: frequency, phrases: phrases, prefixes: prefixes, bigrams: bigrams)
    }
  }

  @inline(__always)
  private static func lookupCached(
    _ buf: UnsafeBufferPointer<UInt8>,
    start: Int,
    end: Int,
    cache: inout [SmallUTF8Key: String]
  ) -> String {
    if let small = SmallUTF8Key(bytes: buf, start: start, end: end) {
      if let cached = cache[small] { return cached }
      let computed = VietnameseSyllableKey.lookupKey(String(decoding: buf[start..<end], as: UTF8.self))
      cache[small] = computed
      return computed
    }
    guard start < end else { return "" }
    return VietnameseSyllableKey.lookupKey(String(decoding: buf[start..<end], as: UTF8.self))
  }

  @inline(__always)
  private static func parseInt(
    _ buf: UnsafeBufferPointer<UInt8>,
    start: Int,
    end: Int,
    positiveOnly: Bool
  ) -> Int? {
    var value = 0
    var sawDigit = false
    var trailingSpace = false
    var i = start
    while i < end {
      let b = buf[i]
      i &+= 1
      if b == 0x20 || b == 0x09 || b == 0x0D {
        if sawDigit { trailingSpace = true }
        continue
      }
      if trailingSpace || b < 0x30 || b > 0x39 { return nil }
      sawDigit = true
      let digit = Int(b &- 0x30)
      let (next, overflow1) = value.multipliedReportingOverflow(by: 10)
      if overflow1 { return nil }
      let (sum, overflow2) = next.addingReportingOverflow(digit)
      if overflow2 { return nil }
      value = sum
    }
    guard sawDigit else { return nil }
    return (!positiveOnly || value > 0) ? value : nil
  }

  /// Phân tích hai tệp ngay, đồng bộ (gọi ở nền lúc khởi động; test gọi trước khi tra).
  func warmUp() { _ = loadSynchronously() }

  /// Đã nạp xong chưa.
  var isLoaded: Bool {
    state.withLock { $0.tables != nil }
  }

  /// Tần suất âm tiết (Zipf × 100, ~100…730); `0` khi không có trong từ điển tự sửa.
  /// Không phân biệt kiểu đặt dấu thanh cũ/mới (`hòa` ≡ `hoà`, `tụy` ≡ `tuỵ`).
  func frequency(_ syllable: String) -> Int {
    let key = VietnameseSyllableKey.lookupKey(syllable)
    guard !key.isEmpty else { return 0 }
    return loaded().frequency[key] ?? 0
  }

  func containsSyllable(_ syllable: String) -> Bool {
    frequency(syllable) > 0
  }

  /// Tần suất cụm (Zipf × 100, sàn 100) của `words` (2–4 âm tiết, theo thứ tự);
  /// `0` khi không phải cụm trong từ điển (hoặc chưa nạp xong).
  func phraseFrequency(_ words: [String]) -> Int {
    guard Self.phraseSyllableRange.contains(words.count) else { return 0 }
    return loaded().phrases[Self.phraseKey(words)] ?? 0
  }

  /// `words` (2–4 âm tiết, theo thứ tự) là một từ ghép / thành ngữ trong từ điển.
  func containsPhrase(_ words: [String]) -> Bool {
    phraseFrequency(words) > 0
  }

  /// `words` (1…3 âm tiết) là tiền tố THỰC SỰ (ngắn hơn) của ít nhất một cụm trong từ điển.
  func isPhrasePrefix(_ words: [String]) -> Bool {
    guard !words.isEmpty, words.count < Self.phraseSyllableRange.upperBound else { return false }
    return loaded().prefixes.contains(Self.phraseKey(words))
  }

  /// Bảng cặp âm tiết liền nhau trên Wikipedia (`BigramTable`); rỗng khi thiếu / hỏng tệp.
  var bigramTable: BigramTable { loaded().bigrams }

  private static func phraseKey(_ words: [String]) -> String {
    VietnameseSyllableKey.phraseLookupKey(words)
  }

  /// Bảng để tra trên đường gõ phím: KHÔNG BAO GIỜ chờ phân tích tệp. Chưa nạp xong →
  /// khởi động nạp ở nền (một lần) và trả bảng rỗng (bộ sửa coi như không có dữ liệu,
  /// giữ hành vi cũ).
  private func loaded() -> Tables {
    let (existing, shouldStart): (Tables?, Bool) = state.withLock { s in
      if let tables = s.tables {
        return (tables, false)
      }
      let start = !s.loadStarted
      s.loadStarted = true
      return (nil, start)
    }
    if let existing { return existing }
    if shouldStart {
      DispatchQueue.global(qos: .userInitiated).async { [self] in _ = loadSynchronously() }
    }
    return Tables.empty
  }

  private func loadSynchronously() -> Tables {
    parseLock.lock()
    defer { parseLock.unlock() }
    if let existing = state.withLock({ s -> Tables? in
      s.loadStarted = true
      return s.tables
    }) {
      return existing
    }
    let t = loader()
    state.withLock { $0.tables = t }
    return t
  }
}
