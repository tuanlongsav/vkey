//
//  TypoCorrector.swift
//  vkey
//
//  Xếp hạng ứng viên sửa lỗi gõ thừa / lặp phím (`khoongg` → "không", `thhanhf` →
//  "thành") theo: loại sửa phím, tần suất âm tiết trong từ điển tự sửa, từ ghép 2–3
//  âm tiết với 1–2 từ vừa gõ trước (ngữ cảnh bên trái), và — chỉ như tín hiệu phụ có
//  trần — tần suất các từ / cụm có nghĩa người dùng hay gõ. Thuần Foundation.
//

import Foundation

/// Tần suất các từ / cụm tiếng Việt CÓ NGHĨA người dùng hay gõ (chỉ đọc, từ thống kê
/// cục bộ). Chỉ đổi thứ tự ứng viên, không bao giờ một mình quyết định có sửa hay không.
public struct PersonalUsage: Equatable, Sendable {
  /// Âm tiết (chữ thường, NFC) → số lần.
  public var words: [String: Int] = [:]
  /// Cụm 2–3 âm tiết cách nhau một dấu cách (chữ thường, NFC) → số lần.
  public var phrases: [String: Int] = [:]

  public init(words: [String: Int] = [:], phrases: [String: Int] = [:]) {
    self.words = words
    self.phrases = phrases
  }

  public static let empty = PersonalUsage()
}

public enum TypoCorrector {
  /// Nguồn tra cứu (bên `App/` dựng từ `AutocorrectDictionary` + thống kê).
  public struct Lookup {
    /// Tần suất âm tiết (Zipf × 100); `0` = không phải âm tiết trong từ điển tự sửa.
    public var frequency: (String) -> Int
    /// 2–3 âm tiết theo thứ tự là một từ ghép trong từ điển.
    public var containsPhrase: ([String]) -> Bool
    public var personal: PersonalUsage = .empty

    public init(
      frequency: @escaping (String) -> Int,
      containsPhrase: @escaping ([String]) -> Bool,
      personal: PersonalUsage = .empty
    ) {
      self.frequency = frequency
      self.containsPhrase = containsPhrase
      self.personal = personal
    }
  }

  public enum ContextMatch: Int, Comparable, Sendable {
    case none, personalPhrase, bigram, trigram
    public static func < (lhs: ContextMatch, rhs: ContextMatch) -> Bool { lhs.rawValue < rhs.rawValue }
  }

  public struct Candidate: Equatable {
    /// Chữ thường, NFC.
    public let word: String
    public let edit: KeySpaceCorrector.Edit
    public let context: ContextMatch
    /// Tần suất âm tiết (Zipf) trong từ điển tự sửa.
    public let zipf: Double
    /// Điểm xếp hạng (gồm cả tần suất từ cá nhân).
    public let score: Double
    /// Điểm KHÔNG gồm tần suất từ cá nhân — dùng để quyết định có chắc chắn hay không,
    /// nên thói quen cá nhân chỉ đổi thứ tự, không một mình bật tự sửa.
    public var confidenceScore: Double? = nil
  }

  public struct Result: Equatable {
    /// Điểm giảm dần.
    public let candidates: [Candidate]
    /// Đủ chắc để tự thay mà không hỏi.
    public let isConfident: Bool
    /// Chữ gõ ra từ chính chuỗi phím gốc đã là âm tiết có tần suất thực (trên mức sàn)
    /// trong từ điển tự sửa — bên gọi không được thay nó. Âm tiết chỉ có mức sàn (vd
    /// "khoong", chỉ gõ ra được bằng `khooong`) không tính.
    public var originalIsWord = false

    public var best: Candidate? { candidates.first }
    public var words: [String] { candidates.map(\.word) }

    public static let empty = Result(candidates: [], isConfident: false)
  }

  // MARK: Trọng số

  /// Điểm cộng theo loại sửa.
  public static func editWeight(_ edit: KeySpaceCorrector.Edit) -> Double {
    switch edit {
    case .dropDuplicate: return 0
    case .collapseRun: return -1.0
    case .dropKey: return -1.5
    // Đảo phím dễ sinh chữ mất dấu (VNI `a2`↔ huỷ thanh) mà tần suất lại cao.
    case .swapAdjacent: return -2.0
    }
  }

  public static let frequencyWeight = 0.6          // mỗi đơn vị Zipf
  public static let trigramBonus = 3.0
  public static let bigramBonus = 2.0
  public static let personalPhraseCap = 1.5
  public static let personalWordCap = 0.6
  /// Cách biệt điểm tối thiểu giữa hạng 1 và hạng 2 để coi là chắc chắn.
  public static let confidenceMargin = 1.0
  /// Mức sàn tần suất của từ điển tự sửa (Zipf 1.0 × 100) — âm tiết không có dữ liệu tần suất.
  public static let floorFrequency = 100
  /// Ứng viên duy nhất từ sửa không phải phím trùng: cần Zipf tối thiểu này (hoặc khớp ngữ cảnh).
  public static let singleCandidateMinZipf = 3.0

  // MARK: API

  /// Xếp hạng ứng viên cho chuỗi phím `keys`. `leftContext`: tối đa 2 từ vừa gõ trước
  /// (cũ → mới, chữ thường).
  public static func rank(
    keys: String,
    method: TypingMethods,
    env: TypingEnvironment,
    leftContext: [String],
    lookup: Lookup
  ) -> Result {
    let typed = KeySpaceCorrector.typedVariants(keys: keys, method: method, env: env)
    var result = rank(typedVariants: typed, leftContext: leftContext, lookup: lookup)
    let original = KeySpaceCorrector.typed(Array(keys), method: method, env: env)
    result.originalIsWord = lookup.frequency(original.nfcLowercased) > floorFrequency
    return result
  }

  /// Phần xếp hạng thuần (tách để test không cần engine).
  public static func rank(
    typedVariants: [(word: String, edit: KeySpaceCorrector.Edit)],
    leftContext: [String],
    lookup: Lookup
  ) -> Result {
    let context = Array(leftContext.suffix(2)).map(\.nfcLowercased)
    var seen: Set<String> = []
    var scored: [Candidate] = []
    for (rawWord, edit) in typedVariants {
      let word = rawWord.nfcLowercased
      guard !word.isEmpty, seen.insert(word).inserted else { continue }
      let freq = lookup.frequency(word)
      guard freq > 0 else { continue }

      let zipf = Double(freq) / 100
      var score = editWeight(edit) + frequencyWeight * zipf
      var match = ContextMatch.none
      if context.count == 2, lookup.containsPhrase(context + [word]) {
        score += trigramBonus
        match = .trigram
      } else if let prev = context.last, lookup.containsPhrase([prev, word]) {
        score += bigramBonus
        match = .bigram
      }
      if let prev = context.last {
        var personalCount = lookup.personal.phrases["\(prev) \(word)"] ?? 0
        if context.count == 2 {
          personalCount += lookup.personal.phrases[(context + [word]).joined(separator: " ")] ?? 0
        }
        if personalCount > 0 {
          score += min(personalPhraseCap, 0.5 * log2(1 + Double(personalCount)))
          if match == .none { match = .personalPhrase }
        }
      }
      let confidenceScore = score
      if let count = lookup.personal.words[word], count > 0 {
        score += min(personalWordCap, 0.2 * log2(1 + Double(count)))
      }
      scored.append(Candidate(
        word: word, edit: edit, context: match, zipf: zipf, score: score,
        confidenceScore: confidenceScore))
    }

    scored.sort {
      if abs($0.score - $1.score) > 1e-9 { return $0.score > $1.score }
      if $0.edit != $1.edit { return $0.edit < $1.edit }
      return $0.word < $1.word
    }
    return Result(candidates: scored, isConfident: isConfident(scored))
  }

  private static func isConfident(_ ranked: [Candidate]) -> Bool {
    guard let top = ranked.first else { return false }
    if ranked.count >= 2 {
      let topBase = top.confidenceScore ?? top.score
      let bestOther = ranked.dropFirst().map { $0.confidenceScore ?? $0.score }.max() ?? -.infinity
      return topBase - bestOther >= confidenceMargin
    }
    if top.edit.isRepeatedKey || top.context >= .bigram { return true }
    return top.zipf >= singleCandidateMinZipf
  }
}
