//
//  SyllableIndex.swift
//  vkey
//
//  Chỉ mục âm tiết thật, bất biến, tra trên đường nóng mỗi phím gõ.
//
//  So "âm tiết thật" theo KHOÁ CHUẨN, không so chuỗi: từ điển nhúng chỉ có kiểu
//  dấu mới (`khoẻ`, `hoà`), so chuỗi sẽ trả phím thô oan cho người đặt dấu kiểu
//  cũ (`khỏe`, `hòa`). Khoá chuẩn không phụ thuộc vị trí đặt dấu thanh, dạng
//  NFC/NFD hay hoa/thường.
//
//  Mã hoá khoá (chuỗi ASCII, thường ≤ 15 byte nên Swift giữ nội tuyến, không cấp
//  phát heap):
//    - mỗi chữ cái một byte: `a`…`z` cho chữ không mũ/móc/trăng; chữ mang dấu
//      phụ viết HOA: `A`=â, `B`=ă, `E`=ê, `O`=ô, `P`=ơ, `U`=ư, `D`=đ;
//    - cuối cùng một chữ số thanh: `0` ngang, `1` sắc, `2` huyền, `3` hỏi,
//      `4` ngã, `5` nặng.
//  Ví dụ: `khoẻ`, `khỏe`, `KHOẺ` → `khoe3`; `người` → `ngUPi2`; `đa` → `Da0`.
//  Như vậy khoá = (chữ gập dấu, thanh, vị trí + loại mũ/móc/trăng, có đ hay không).
//

import Foundation
import VKeyCore

struct SyllableIndex: Sendable {
  /// Khoá chuẩn của mọi âm tiết thật.
  private let realKeys: Set<String>
  /// Khoá của mọi chuỗi "đang gõ dở" còn đường tới một âm tiết thật: mỗi tiền tố
  /// (theo chữ) của âm tiết thật, với mọi tập con dấu phụ của tiền tố đó (dấu
  /// phụ chưa gõ có thể gõ thêm sau), thanh ngang hoặc đúng thanh của âm tiết
  /// (thanh nhảy chỗ khi gõ thêm nên không xét vị trí).
  private let reachKeys: Set<String>

  /// Chỉ mục rỗng — chưa dựng xong. Hành xử "không có từ lạ": `isReal` và
  /// `canReach` luôn trả `true` (thà bỏ sót còn hơn trả phím thô oan).
  static let empty = SyllableIndex(realKeys: [], reachKeys: [])

  var isEmpty: Bool { realKeys.isEmpty }

  /// Số âm tiết thật (khác khoá chuẩn) trong chỉ mục.
  var syllableCount: Int { realKeys.count }

  /// Số khoá "còn đường gõ tiếp" (để đo bộ nhớ).
  var reachKeyCount: Int { reachKeys.count }

  private init(realKeys: Set<String>, reachKeys: Set<String>) {
    self.realKeys = realKeys
    self.reachKeys = reachKeys
  }

  /// `words`: từ/âm tiết tiếng Việt; từ nhiều âm tiết (cách bởi khoảng trắng
  /// hoặc `-`) được tách lấy từng âm tiết. Mục không phải âm tiết chữ cái bị bỏ.
  init(words: some Sequence<String>) {
    self.init(words: words, extra: [String](), denying: [String]())
  }

  /// Như `init(words:)` nhưng loại các âm tiết có khoá trùng một mục `denying`
  /// gồm đúng một âm tiết (từ điển cá nhân "chặn"); mục chặn nhiều âm tiết không
  /// loại các âm tiết thành phần.
  init(words: some Sequence<String>, denying denied: some Sequence<String>) {
    self.init(words: words, extra: [String](), denying: denied)
  }

  /// Dựng chỉ mục từ hai nguồn nối tiếp nhau (tránh tạo `Set.union` sao chép toàn bộ
  /// từ điển chính chỉ để cộng vài mục `keep`), đồng thời loại các âm tiết trong `denying`.
  init(
    words: some Sequence<String>,
    extra: some Sequence<String>,
    denying denied: some Sequence<String> = [String]()
  ) {
    var deniedKeys = Set<String>()
    for entry in denied {
      let parts = Self.syllables(in: entry)
      if parts.count == 1, let key = VietnameseSyllableKey.canonicalKey(parts[0]) {
        deniedKeys.insert(key)
      }
    }

    let estWords = words.underestimatedCount + extra.underestimatedCount
    var real = Set<String>()
    var reach = Set<String>()
    if estWords > 0 {
      real.reserveCapacity(estWords)
      // Đo thực tế trên từ điển Việt: 7,2k âm tiết → ~13,0k khoá tiền tố duy nhất (~1,8×).
      reach.reserveCapacity(min(32_000, estWords * 2))
    }

    var scratchBytes = [UInt8](repeating: 0, count: 16)
    var modifiedPositions: [Int] = []
    modifiedPositions.reserveCapacity(8)

    func ingest(_ source: some Sequence<String>) {
      for word in source {
        for part in Self.syllables(in: word) {
          guard let (letters, tone) = VietnameseSyllableKey.decodeToArray(part) else { continue }
          let key = VietnameseSyllableKey.key(letters[...], tone: tone)
          guard !deniedKeys.contains(key), real.insert(key).inserted else { continue }
          Self.insertReachKeys(
            letters: letters,
            tone: tone,
            scratchBytes: &scratchBytes,
            modifiedPositions: &modifiedPositions,
            into: &reach
          )
        }
      }
    }

    ingest(words)
    ingest(extra)
    self.init(realKeys: real, reachKeys: reach)
  }

  // MARK: - Tra

  /// Khoá chuẩn (uỷ quyền về `VietnameseSyllableKey` trong `VKeyCore`).
  static func canonicalKey(_ syllable: String) -> String? {
    VietnameseSyllableKey.canonicalKey(syllable)
  }

  /// `syllable` là âm tiết thật (không phân biệt kiểu dấu cũ/mới, NFC/NFD,
  /// hoa/thường): `khoẻ` ≡ `khỏe`, `hoà` ≡ `hòa`, `THÌ` ≡ `thì`.
  /// Chỉ mục rỗng → `true`.
  func isReal(_ syllable: String) -> Bool {
    if realKeys.isEmpty { return true }
    guard let key = Self.canonicalKey(syllable) else { return false }
    return realKeys.contains(key)
  }

  /// Còn đường gõ tiếp tới một âm tiết thật: `s` (chuỗi ĐÃ biến đổi đang gõ dở)
  /// là tiền tố theo chữ gập dấu của ít nhất một âm tiết thật mà
  ///   - mọi mũ/móc/trăng/đ đã có trong `s` có đúng ở vị trí đó của âm tiết thật
  ///     (dấu phụ chưa gõ thì có thể gõ thêm sau), và
  ///   - thanh đã có (nếu không phải ngang) đúng là thanh của âm tiết thật, KHÔNG
  ///     xét vị trí (thanh nhảy chỗ khi gõ thêm: `hoà` → `hoàn`).
  /// `tìe`, `thì`, `ngư`, `ư`, `nguyê`, `đ`, `gi`, `qu` → `true`; `thưk`, `qưa` → `false`.
  /// Chuỗi rỗng hoặc chỉ mục rỗng → `true`.
  func canReach(_ s: String) -> Bool {
    if reachKeys.isEmpty || s.isEmpty { return true }
    guard let key = Self.canonicalKey(s) else { return false }
    return reachKeys.contains(key)
  }

  // MARK: - Dựng

  private static func syllables(in word: String) -> [Substring] {
    word.split(whereSeparator: { $0.isWhitespace || $0 == "-" })
  }

  /// Số dấu phụ tối đa trong một tiền tố được liệt kê mọi tập con (âm tiết tiếng
  /// Việt có nhiều nhất 3: `đường`); vượt ngưỡng (mục lạ từ từ điển cá nhân) chỉ
  /// thêm hai biến thể đủ dấu phụ / không dấu phụ.
  private static let maxEnumeratedModifiers = 4

  private static func insertReachKeys(
    letters: [UInt8],
    tone: UInt8,
    scratchBytes: inout [UInt8],
    modifiedPositions: inout [Int],
    into reach: inout Set<String>
  ) {
    if scratchBytes.count < letters.count {
      scratchBytes = [UInt8](repeating: 0, count: letters.count)
    }
    for i in 0..<letters.count {
      scratchBytes[i] = letters[i]
    }
    modifiedPositions.removeAll(keepingCapacity: true)
    var hasVowel = false

    for length in 1...letters.count {
      let idx = length - 1
      let ch = letters[idx]
      if VietnameseSyllableKey.isModified(ch) {
        modifiedPositions.append(idx)
      }
      if !hasVowel && VietnameseSyllableKey.isVowel(ch) {
        hasVowel = true
      }

      let modCount = modifiedPositions.count
      if modCount <= maxEnumeratedModifiers {
        let full = (1 << modCount) - 1
        for mask in 0...full {
          for bit in 0..<modCount {
            let pos = modifiedPositions[bit]
            scratchBytes[pos] = (mask & (1 << bit)) == 0
              ? VietnameseSyllableKey.baseLetter(letters[pos])
              : letters[pos]
          }
          reach.insert(VietnameseSyllableKey.key(bytes: scratchBytes, count: length, tone: 0))
          if tone != 0, hasVowel {
            reach.insert(VietnameseSyllableKey.key(bytes: scratchBytes, count: length, tone: tone))
          }
        }
      } else {
        // Không liệt kê mọi tập con: phát biến thể bỏ mọi dấu phụ rồi khôi phục đủ dấu phụ
        // (khôi phục về `letters` đảm bảo bất biến `scratchBytes[0..<length] == letters[0..<length]`).
        for pos in modifiedPositions {
          scratchBytes[pos] = VietnameseSyllableKey.baseLetter(letters[pos])
        }
        reach.insert(VietnameseSyllableKey.key(bytes: scratchBytes, count: length, tone: 0))
        if tone != 0, hasVowel {
          reach.insert(VietnameseSyllableKey.key(bytes: scratchBytes, count: length, tone: tone))
        }
        for pos in modifiedPositions {
          scratchBytes[pos] = letters[pos]
        }
        reach.insert(VietnameseSyllableKey.key(bytes: scratchBytes, count: length, tone: 0))
        if tone != 0, hasVowel {
          reach.insert(VietnameseSyllableKey.key(bytes: scratchBytes, count: length, tone: tone))
        }
      }
    }
  }
}
