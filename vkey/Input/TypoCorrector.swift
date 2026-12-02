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
struct PersonalUsage: Equatable, Sendable {
  /// Âm tiết (chữ thường, NFC) → số lần.
  var words: [String: Int] = [:]
  /// Cụm 2–3 âm tiết cách nhau một dấu cách (chữ thường, NFC) → số lần.
  var phrases: [String: Int] = [:]

  static let empty = PersonalUsage()
}

enum TypoCorrector {
  /// Nguồn tra cứu (bên `App/` dựng từ `AutocorrectDictionary` + thống kê).
  struct Lookup {
    /// Tần suất âm tiết (Zipf × 100); `0` = không phải âm tiết trong từ điển tự sửa.
    var frequency: (String) -> Int
    /// 2–3 âm tiết theo thứ tự là một từ ghép trong từ điển.
    var containsPhrase: ([String]) -> Bool
    var personal: PersonalUsage = .empty
  }

  enum ContextMatch: Int, Comparable, Sendable {
    case none, personalPhrase, bigram, trigram
    static func < (lhs: ContextMatch, rhs: ContextMatch) -> Bool { lhs.rawValue < rhs.rawValue }
  }

  struct Candidate: Equatable {
    /// Chữ thường, NFC.
    let word: String
    let edit: KeySpaceCorrector.Edit
    let context: ContextMatch
    /// Tần suất âm tiết (Zipf) trong từ điển tự sửa.
    let zipf: Double
    /// Điểm xếp hạng (gồm cả tần suất từ cá nhân).
    let score: Double
    /// Điểm KHÔNG gồm tần suất từ cá nhân — dùng để quyết định có chắc chắn hay không,
    /// nên thói quen cá nhân chỉ đổi thứ tự, không một mình bật tự sửa.
    var confidenceScore: Double? = nil
  }

  struct Result: Equatable {
    /// Điểm giảm dần.
    let candidates: [Candidate]
    /// Đủ chắc để tự thay mà không hỏi.
    let isConfident: Bool
    /// Chữ gõ ra từ chính chuỗi phím gốc đã là âm tiết có tần suất thực (trên mức sàn)
    /// trong từ điển tự sửa — bên gọi không được thay nó. Âm tiết chỉ có mức sàn (vd
    /// "khoong", chỉ gõ ra được bằng `khooong`) không tính.
    var originalIsWord = false

    var best: Candidate? { candidates.first }
    var words: [String] { candidates.map(\.word) }

    static let empty = Result(candidates: [], isConfident: false)
  }

  // MARK: Trọng số

  /// Điểm cộng theo loại sửa.
  static func editWeight(_ edit: KeySpaceCorrector.Edit) -> Double {
    switch edit {
    case .dropDuplicate: return 0
    case .collapseRun: return -1.0
    case .dropKey: return -1.5
    // Đảo phím dễ sinh chữ mất dấu (VNI `a2`↔ huỷ thanh) mà tần suất lại cao.
    case .swapAdjacent: return -2.0
    }
  }

  static let frequencyWeight = 0.6          // mỗi đơn vị Zipf
  static let trigramBonus = 3.0
  static let bigramBonus = 2.0
  static let personalPhraseCap = 1.5
  static let personalWordCap = 0.6
  /// Cách biệt điểm tối thiểu giữa hạng 1 và hạng 2 để coi là chắc chắn.
  static let confidenceMargin = 1.0
  /// Mức sàn tần suất của từ điển tự sửa (Zipf 1.0 × 100) — âm tiết không có dữ liệu tần suất.
  static let floorFrequency = 100
  /// Ứng viên duy nhất từ sửa không phải phím trùng: cần Zipf tối thiểu này (hoặc khớp ngữ cảnh).
  static let singleCandidateMinZipf = 3.0

  // MARK: API

  /// Xếp hạng ứng viên cho chuỗi phím `keys`. `leftContext`: tối đa 2 từ vừa gõ trước
  /// (cũ → mới, chữ thường).
  static func rank(
    keys: String,
    method: TypingMethods,
    env: TypingEnvironment,
    leftContext: [String],
    lookup: Lookup
  ) -> Result {
    let typed = KeySpaceCorrector.typedVariants(keys: keys, method: method, env: env)
    var result = rank(typedVariants: typed, leftContext: leftContext, lookup: lookup)
    let original = KeySpaceCorrector.typed(Array(keys), method: method, env: env)
    result.originalIsWord = lookup.frequency(normalize(original)) > floorFrequency
    return result
  }

  /// Phần xếp hạng thuần (tách để test không cần engine).
  static func rank(
    typedVariants: [(word: String, edit: KeySpaceCorrector.Edit)],
    leftContext: [String],
    lookup: Lookup
  ) -> Result {
    let context = Array(leftContext.suffix(2)).map(normalize)
    var seen: Set<String> = []
    var scored: [Candidate] = []
    for (rawWord, edit) in typedVariants {
      let word = normalize(rawWord)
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

  static func normalize(_ s: String) -> String {
    s.lowercased().precomposedStringWithCanonicalMapping
  }
}
