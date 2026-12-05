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
    /// 2–4 âm tiết theo thứ tự là một từ ghép / thành ngữ trong từ điển.
    public var containsPhrase: ([String]) -> Bool
    /// Tần suất cụm 2–4 âm tiết (Zipf × 100, sàn 100); `0` = không phải cụm. Mặc định suy
    /// từ `containsPhrase` (mọi cụm ở mức sàn).
    public var phraseFrequency: ([String]) -> Int
    /// 1–3 âm tiết là tiền tố thực sự của ít nhất một cụm (cụm còn đang mở).
    public var isPhrasePrefix: ([String]) -> Bool
    public var personal: PersonalUsage = .empty
    /// Tầng mở rộng có thử thay một chữ bằng phím kề QWERTY không (cài đặt "Sửa gõ nhầm phím
    /// kề"). Đọc trong `Lookup` vì bảng này dựng lười đúng lúc xếp hạng.
    public var adjacentKeyCorrection: Bool = true

    public init(
      frequency: @escaping (String) -> Int,
      containsPhrase: @escaping ([String]) -> Bool,
      personal: PersonalUsage = .empty,
      phraseFrequency: (([String]) -> Int)? = nil,
      isPhrasePrefix: @escaping ([String]) -> Bool = { _ in false },
      adjacentKeyCorrection: Bool = true
    ) {
      self.adjacentKeyCorrection = adjacentKeyCorrection
      self.frequency = frequency
      self.containsPhrase = containsPhrase
      self.phraseFrequency = phraseFrequency ?? { containsPhrase($0) ? 100 : 0 }
      self.isPhrasePrefix = isPhrasePrefix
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
    /// Phần điểm cụm đến từ TẦN SUẤT cụm (trên mức sàn). Khi so hai ứng viên cùng khớp cụm,
    /// phần này bị bỏ khỏi độ chắc chắn: tần suất chỉ đổi thứ tự giữa hai cụm cùng hợp lệ.
    public var phraseFrequencyBonus: Double = 0

    /// Được tự áp ở những nhánh chỉ cho sửa "an toàn": sửa tất định (gõ lặp phím, chính tả
    /// phụ âm đầu), hoặc sửa phỏng đoán đã khớp cụm với ngữ cảnh trái.
    public var isAutoApplicable: Bool {
      edit.isDeterministic || (edit.requiresContext && context >= .bigram)
    }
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
    // Tất định: phụ âm đầu sai luật chỉ có một cách sửa.
    case .initialSpelling: return 0
    case .collapseRun: return -1.0
    case .insertMark: return -1.0
    case .dropKey: return -1.5
    // Đảo phím dễ sinh chữ mất dấu (VNI `a2`↔ huỷ thanh) mà tần suất lại cao.
    case .swapAdjacent: return -2.0
    case .adjacentKey: return -2.0
    }
  }

  public static let frequencyWeight = 0.6          // mỗi đơn vị Zipf
  /// Số từ ngữ cảnh tối đa dùng để chia cụm (cụm dài nhất 4 âm tiết = 3 từ trước + ứng viên).
  public static let contextWords = PhraseSegmenter.maxPhraseLength - 1
  /// Ứng viên cùng từ ngay trước tạo thành tiền tố của một cụm dài hơn (cụm đang mở, chưa
  /// trọn): cộng nhẹ, không tính là khớp cụm.
  public static let openPhraseBonus = 0.5
  public static let personalPhraseCap = 1.5
  public static let personalWordCap = 0.6
  /// Cách biệt điểm tối thiểu giữa hạng 1 và hạng 2 để coi là chắc chắn.
  public static let confidenceMargin = 1.0
  /// Mức sàn tần suất của từ điển tự sửa (Zipf 1.0 × 100) — âm tiết không có dữ liệu tần suất.
  public static let floorFrequency = 100
  /// Ứng viên duy nhất từ sửa không phải phím trùng: cần Zipf tối thiểu này (hoặc khớp ngữ cảnh).
  public static let singleCandidateMinZipf = 3.0

  // MARK: API

  /// Xếp hạng ứng viên cho chuỗi phím `keys`. `leftContext`: các từ vừa gõ trước (cũ → mới,
  /// chữ thường; dùng tối đa `contextWords` từ cuối). `extended`: thêm biến thể tầng mở rộng
  /// (chèn phím dấu, phím kề). `rightContext`: từ ĐÃ gõ ngay sau (sửa ngược từ trước, xem
  /// `CommitPolicy.retroCorrection`), rỗng ở đường gõ thường.
  public static func rank(
    keys: String,
    method: TypingMethods,
    env: TypingEnvironment,
    leftContext: [String],
    rightContext: String? = nil,
    lookup: Lookup,
    extended: Bool = false,
    reusingBasic basic: [(word: String, edit: KeySpaceCorrector.Edit)]? = nil
  ) -> Result {
    let typed = KeySpaceCorrector.typedVariants(
      keys: keys, method: method, env: env, extended: extended,
      includeAdjacentKey: lookup.adjacentKeyCorrection, reusingBasic: basic)
    var result = rank(
      typedVariants: typed, leftContext: leftContext, rightContext: rightContext, lookup: lookup)
    let original = KeySpaceCorrector.typed(Array(keys), method: method, env: env)
    result.originalIsWord = lookup.frequency(original.nfcLowercased) > floorFrequency
    return result
  }

  /// Phần xếp hạng thuần (tách để test không cần engine).
  ///
  /// Có `rightContext` (từ gõ ngay sau ứng viên): điểm cụm của ứng viên là điểm chia cụm
  /// [ngữ cảnh trái + ứng viên + từ sau] trừ điểm của riêng ngữ cảnh trái, và ứng viên chỉ
  /// "khớp cụm" (`ContextMatch` ≥ `.bigram`) khi nó cùng cụm với TỪ SAU — cụm chỉ với ngữ cảnh
  /// trái thì đã xét được lúc ứng viên xuống từ. Không cộng cụm đang mở / cụm cá nhân.
  public static func rank(
    typedVariants: [(word: String, edit: KeySpaceCorrector.Edit)],
    leftContext: [String],
    rightContext: String? = nil,
    lookup: Lookup
  ) -> Result {
    let right = rightContext.map { [$0.nfcLowercased] } ?? []
    let context = Array(leftContext.suffix(right.isEmpty ? contextWords : contextWords - 1))
      .map(\.nfcLowercased)
    let personalContext = Array(context.suffix(2))
    let contextScore = PhraseSegmenter.best(context, phraseFrequency: lookup.phraseFrequency).score
    // Cùng phép chia nhưng mọi cụm ở mức sàn: điểm này quyết định "khớp cụm" và độ chắc
    // chắn, nên tần suất cụm (Wikipedia) chỉ đổi thứ tự giữa hai cụm cùng hợp lệ ("hải quân"
    // / "hải quan"), không một mình bật tự sửa.
    let floorPhrase: ([String]) -> Int = { lookup.phraseFrequency($0) > 0 ? 100 : 0 }
    let contextFloorScore = PhraseSegmenter.best(context, phraseFrequency: floorPhrase).score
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
      /// Phần điểm không tính vào độ chắc chắn: cụm đang mở (tiền tố), và tần suất cụm (cộng
      /// lại có điều kiện qua `phraseFrequencyBonus`).
      var orderingOnly = 0.0
      var phraseFrequencyBonus = 0.0
      // Điểm biên khi chia cụm [ngữ cảnh + ứng viên] (xem `PhraseSegmenter`).
      let full = PhraseSegmenter.gain(
        of: word, after: context, before: right, contextScore: contextScore,
        phraseFrequency: lookup.phraseFrequency)
      let floor = PhraseSegmenter.gain(
        of: word, after: context, before: right, contextScore: contextFloorScore,
        phraseFrequency: floorPhrase)
      if full.gain > 1e-9 || floor.gain > 1e-9 {
        score += full.gain
        phraseFrequencyBonus = max(0, full.gain - floor.gain)
        orderingOnly = full.gain - floor.gain
        if floor.gain >= PhraseSegmenter.minimumMatchGain, floor.phraseLength >= 2 {
          match = floor.phraseLength >= 3 ? .trigram : .bigram
        }
      } else if right.isEmpty, let prev = context.last, lookup.isPhrasePrefix([prev, word]) {
        score += openPhraseBonus
        orderingOnly = openPhraseBonus
      }
      if right.isEmpty, let prev = personalContext.last {
        var personalCount = lookup.personal.phrases["\(prev) \(word)"] ?? 0
        if personalContext.count == 2 {
          personalCount += lookup.personal.phrases[(personalContext + [word]).joined(separator: " ")] ?? 0
        }
        if personalCount > 0 {
          score += min(personalPhraseCap, 0.5 * log2(1 + Double(personalCount)))
          if match == .none { match = .personalPhrase }
        }
      }
      let confidenceScore = score - orderingOnly
      if let count = lookup.personal.words[word], count > 0 {
        score += min(personalWordCap, 0.2 * log2(1 + Double(count)))
      }
      scored.append(Candidate(
        word: word, edit: edit, context: match, zipf: zipf, score: score,
        confidenceScore: confidenceScore, phraseFrequencyBonus: phraseFrequencyBonus))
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
    // Sửa phỏng đoán (chèn phím dấu, phím kề) chỉ chắc khi khớp cụm với ngữ cảnh.
    if top.edit.requiresContext, top.context < .bigram { return false }
    if ranked.count >= 2 {
      // Hai ứng viên cùng khớp cụm: so ở mức sàn (bỏ tần suất cụm); chỉ một bên khớp cụm
      // thì tần suất cụm của nó là bằng chứng thật, được tính.
      func base(_ c: Candidate, against other: Candidate) -> Double {
        let bothPhrase = c.context >= .bigram && other.context >= .bigram
        return (c.confidenceScore ?? c.score) + (bothPhrase ? 0 : c.phraseFrequencyBonus)
      }
      return ranked.dropFirst().allSatisfy { other in
        base(top, against: other) - base(other, against: top) >= confidenceMargin
      }
    }
    if top.edit.isDeterministic || top.context >= .bigram { return true }
    return top.zipf >= singleCandidateMinZipf
  }
}
