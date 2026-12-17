//
//  AutocorrectDictionaryParser.swift
//  vkey
//
//  Bộ phân tích UTF-8 không cấp phát trung gian cho `autocorrect-syllables.tsv`
//  và `autocorrect-phrases.txt` (tách khỏi `AutocorrectDictionary.swift`).
//

import Foundation
import VKeyCore
import VKeyPhraseTable

enum AutocorrectDictionaryParser {
  /// Khoá tạm 16 byte lưu trực tiếp tối đa 15 byte UTF-8 thô + độ dài, dùng riêng khi
  /// nạp từ điển để cache `rawWord → lookupKey` bằng so sánh 2 thanh ghi `UInt64`
  /// (tránh băm chuẩn hoá Unicode trên ~185k âm tiết khi nạp tệp cụm).
  struct SmallUTF8Key: Hashable {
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

  /// Quét `autocorrect-syllables.tsv` thành bảng tần suất âm tiết, đồng thời điền
  /// `keyCache` để bước phân tích tệp cụm tái dùng.
  static func parseSyllables(
    _ sylRaw: inout String,
    cache keyCache: inout [SmallUTF8Key: String]
  ) -> [String: Int] {
    var frequency: [String: Int] = [:]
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
             let value = parseInt(buf, start: tab &+ 1, end: lineEnd, positiveOnly: false) {
            let key = lookupCached(buf, start: lineStart, end: tab, cache: &keyCache)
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
    return frequency
  }

  /// Quét `autocorrect-phrases.txt` thành bảng cụm. `cache`: khoá chuẩn của âm tiết ngắn đã
  /// gặp (dùng chung với bước đọc tệp âm tiết).
  static func parsePhrases(
    _ phrRaw: inout String,
    cache keyCache: inout [SmallUTF8Key: String]
  ) -> CompactPhraseTable {
    // Số dòng (ước số cụm) để định cỡ bảng một lần, khỏi dựng lại ô băm khi đang nạp.
    var lineCount = 0
    phrRaw.withUTF8 { buf in
      guard var p = buf.baseAddress else { return }
      let end = p + buf.count
      while p < end, let hit = memchr(p, 0x0A, end - p) {
        lineCount &+= 1
        p = UnsafePointer(hit.assumingMemoryBound(to: UInt8.self)) + 1
      }
    }
    var phrases = CompactPhraseTable.Builder(
      expectedPhrases: phrRaw.isEmpty ? 0 : lineCount &+ 1,
      expectedBlobBytes: phrRaw.utf8.count)
    if !phrRaw.isEmpty {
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
            if let n = parseInt(buf, start: tab &+ 1, end: lineEnd, positiveOnly: true) {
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
            let key = lookupCached(buf, start: wordStart, end: i, cache: &keyCache)
            if !key.isEmpty {
              words.append(key)
              if words.count > AutocorrectDictionary.phraseSyllableRange.upperBound {
                break
              }
            }
          }

          if AutocorrectDictionary.phraseSyllableRange.contains(words.count) {
            // Khoá = các âm tiết nối bằng một dấu cách (đúng như `phraseLookupKey`); trùng
            // khoá → giữ giá trị lớn hơn; tiền tố 1…n−1 âm tiết thêm khi cụm mới.
            phrases.beginPhrase()
            for word in words { phrases.appendWord(word) }
            phrases.commitPhrase(value: value)
          }
        }
        lineStart = pos &+ 1
      }
    }
    return phrases.build()
  }

  @inline(__always)
  static func lookupCached(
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
  static func parseInt(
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
}
