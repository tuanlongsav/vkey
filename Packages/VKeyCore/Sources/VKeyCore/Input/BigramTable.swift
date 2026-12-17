//
//  BigramTable.swift
//  VKeyCore
//
//  Số lần hai âm tiết đứng liền nhau trên Wikipedia tiếng Việt đã lọc bài bot
//  (`Resources/autocorrect-bigrams.bin`, dựng bằng `Tools/count_bigrams.py`). Dùng cho
//  `TypoCorrector`: một ứng viên sửa có hay đi sau từ vừa gõ không — kể cả khi cặp không
//  phải từ ghép trong từ điển cụm ("quốc gia" có, "quốc ga" gần như không ai viết).
//
//  Định dạng (little-endian, số không dấu):
//    header 32 byte: "VKBG" · version u32 = 1 · V u32 · P u32 · N u64 · minCount u32 · vocabBytes u32
//    từ vựng (vocabBytes byte): V âm tiết UTF-8, mỗi âm tiết kết bằng "\n", đệm 0x00 tới bội 4
//    unigram: V × u32 · offset hàng: (V + 1) × u32 · vế phải: P × u16 (tăng dần trong hàng)
//    giá trị: P × u8 = round(log2(count) × 8)
//  Cặp có count < minCount không có trong bảng.
//

import Foundation

public struct BigramTable: Sendable {
  /// Số đo liên kết của một cặp (bit, kiểu PMI). Xem `association(_:_:)`.
  public enum Association: Equatable, Sendable {
    /// Một trong hai âm tiết không có trong bảng, hoặc vắng cặp nhưng hai âm tiết quá hiếm
    /// để vắng mặt có nghĩa.
    case unknown
    /// Cặp có trong bảng: `pmi` = log2(c(a,b)·N / (c(a)·c(b))).
    case present(pmi: Double, count: Int)
    /// Cặp vắng dù hai âm tiết đủ phổ biến: `bound` = log2(minCount / E) < 0, cận trên của PMI
    /// (E = c(a)·c(b)/N là số lần kỳ vọng nếu hai âm tiết độc lập).
    case absent(bound: Double)

    /// PMI (cặp có) hoặc cận trên âm (cặp vắng có nghĩa); `0` khi không biết.
    public var score: Double {
      switch self {
      case .unknown: return 0
      case .present(let pmi, _): return pmi
      case .absent(let bound): return bound
      }
    }
  }

  public static let empty = BigramTable()

  private let index: [String: Int]
  private let unigram: [UInt32]
  private let offsets: [UInt32]
  private let right: [UInt16]
  private let values: [UInt8]
  /// Tổng số token âm tiết đã đếm.
  public let totalTokens: Double
  private let log2TotalTokens: Double
  /// Ngưỡng đếm: cặp vắng mặt nghĩa là count < `minCount`.
  public let minCount: Int
  /// Số âm tiết trong từ vựng có khoá trùng một âm tiết trước (bị bỏ). Test kiểm = 0.
  public let duplicateKeys: Int

  public var isEmpty: Bool { right.isEmpty }
  public var vocabularyCount: Int { unigram.count }
  public var pairCount: Int { right.count }

  private init() {
    index = [:]
    unigram = []
    offsets = [0]
    right = []
    values = []
    totalTokens = 0
    log2TotalTokens = 0
    minCount = 1
    duplicateKeys = 0
  }

  /// `nil` khi dữ liệu hỏng / sai phiên bản. Chép bảng ra mảng Swift (~1,5 MB) và dựng chỉ mục
  /// từ vựng một lần (~40 ms ở Debug) — gọi trong lượt nạp nền của `AutocorrectDictionary`;
  /// tra cứu sau đó không cấp phát ngoài khoá chuẩn của âm tiết.
  public init?(data: Data) {
    struct Parsed {
      let index: [String: Int]
      let unigram: [UInt32]
      let offsets: [UInt32]
      let right: [UInt16]
      let values: [UInt8]
      let totalTokens: Double
      let minCount: Int
      let duplicateKeys: Int
    }
    guard let parsed: Parsed = data.withUnsafeBytes({ raw -> Parsed? in
      let bytes = raw.bindMemory(to: UInt8.self)
      let count = bytes.count
      func u32(_ at: Int) -> UInt32? {
        guard at >= 0, at + 4 <= count else { return nil }
        return UInt32(bytes[at]) | UInt32(bytes[at + 1]) << 8
          | UInt32(bytes[at + 2]) << 16 | UInt32(bytes[at + 3]) << 24
      }
      guard count >= 32, bytes[0] == 0x56, bytes[1] == 0x4B, bytes[2] == 0x42, bytes[3] == 0x47,
            u32(4) == 1,
            let v32 = u32(8), let p32 = u32(12), let nLo = u32(16), let nHi = u32(20),
            let min32 = u32(24), let vocab32 = u32(28)
      else { return nil }
      let v = Int(v32), p = Int(p32), vocabBytes = Int(vocab32)
      let vocabStart = 32
      let unigramStart = vocabStart + vocabBytes
      let offsetsStart = unigramStart + 4 * v
      let rightStart = offsetsStart + 4 * (v + 1)
      let valuesStart = rightStart + 2 * p
      guard v > 0, v <= Int(UInt16.max) + 1, vocabBytes % 4 == 0, valuesStart + p == count
      else { return nil }

      var index: [String: Int] = [:]
      index.reserveCapacity(v)
      var duplicates = 0
      var start = vocabStart
      var word = 0
      for i in vocabStart..<unigramStart where bytes[i] == 0x0A {
        guard word < v else { return nil }
        let syllable = String(decoding: bytes[start..<i], as: UTF8.self)
        let key = VietnameseSyllableKey.lookupKey(syllable)
        if !key.isEmpty, index[key] == nil {
          index[key] = word
        } else {
          duplicates += 1
        }
        word += 1
        start = i + 1
      }
      guard word == v else { return nil }

      var unigram = [UInt32](repeating: 0, count: v)
      for i in 0..<v { unigram[i] = u32(unigramStart + 4 * i)! }
      var offsets = [UInt32](repeating: 0, count: v + 1)
      for i in 0...v { offsets[i] = u32(offsetsStart + 4 * i)! }
      guard offsets[0] == 0, Int(offsets[v]) == p, zip(offsets, offsets.dropFirst()).allSatisfy({ $0 <= $1 })
      else { return nil }
      var right = [UInt16](repeating: 0, count: p)
      for i in 0..<p {
        right[i] = UInt16(bytes[rightStart + 2 * i]) | UInt16(bytes[rightStart + 2 * i + 1]) << 8
      }
      let values = Array(bytes[valuesStart..<(valuesStart + p)])
      return Parsed(
        index: index, unigram: unigram, offsets: offsets, right: right, values: values,
        totalTokens: Double(UInt64(nLo) | UInt64(nHi) << 32),
        minCount: max(1, Int(min32)), duplicateKeys: duplicates)
    }) else { return nil }

    self.index = parsed.index
    self.unigram = parsed.unigram
    self.offsets = parsed.offsets
    self.right = parsed.right
    self.values = parsed.values
    self.totalTokens = parsed.totalTokens
    self.log2TotalTokens = parsed.totalTokens > 0 ? log2(parsed.totalTokens) : 0
    self.minCount = parsed.minCount
    self.duplicateKeys = parsed.duplicateKeys
  }

  /// Số lần đếm (đã lượng tử hoá, sai số ≤ 1/16 bit) của cặp `left right`; `nil` khi vắng
  /// (count < `minCount`) hoặc một vế không có trong từ vựng.
  public func count(_ left: String, _ right: String) -> Int? {
    guard !isEmpty,
          let a = index[VietnameseSyllableKey.lookupKey(left)],
          let b = index[VietnameseSyllableKey.lookupKey(right)],
          let q = quantized(a, b)
    else { return nil }
    return Int(exp2(Double(q) / 8).rounded())
  }

  /// Liên kết của cặp `left right` (chữ bất kỳ hoa thường, NFC/NFD, dấu cũ/mới).
  public func association(_ left: String, _ right: String) -> Association {
    guard !isEmpty, let a = vocabularyIndex(of: left), let b = vocabularyIndex(of: right)
    else { return .unknown }
    return association(a, b)
  }

  /// Chỉ số từ vựng của một âm tiết (để tra nhiều cặp chung một vế chỉ chuẩn hoá một lần).
  public func vocabularyIndex(of syllable: String) -> Int? {
    index[VietnameseSyllableKey.lookupKey(syllable)]
  }

  /// Tra chỉ số từ vựng khi caller đã chuẩn hoá sẵn `VietnameseSyllableKey.lookupKey`.
  func vocabularyIndex(forCanonicalKey key: String) -> Int? {
    index[key]
  }

  /// Số lần xuất hiện của âm tiết thứ `i` trong từ vựng.
  public func unigramCount(_ i: Int) -> Int {
    i >= 0 && i < unigram.count ? Int(unigram[i]) : 0
  }

  /// Liên kết theo chỉ số từ vựng (`vocabularyIndex(of:)`).
  public func association(_ a: Int, _ b: Int) -> Association {
    guard totalTokens > 0, a >= 0, b >= 0, a < unigram.count, b < unigram.count else { return .unknown }
    let ca = Double(unigram[a]), cb = Double(unigram[b])
    guard ca > 0, cb > 0 else { return .unknown }
    if let q = quantized(a, b) {
      let log2Count = Double(q) / 8
      let pmi = log2Count + log2TotalTokens - log2(ca) - log2(cb)
      return .present(pmi: pmi, count: Int(exp2(log2Count).rounded()))
    }
    let expected = ca * cb / totalTokens
    guard expected > Double(minCount) else { return .unknown }
    return .absent(bound: log2(Double(minCount) / expected))
  }

  private func quantized(_ a: Int, _ b: Int) -> UInt8? {
    var lo = Int(offsets[a]), hi = Int(offsets[a + 1])
    let target = UInt16(truncatingIfNeeded: b)
    while lo < hi {
      let mid = (lo + hi) >> 1
      let value = right[mid]
      if value == target { return values[mid] }
      if value < target { lo = mid + 1 } else { hi = mid }
    }
    return nil
  }
}
