//
//  TypoCorrector.swift
//  VKeyCore
//
//  Xếp hạng ứng viên sửa lỗi gõ thừa / lặp phím (`khoongg` → "không", `thhanhf` →
//  "thành") theo: loại sửa phím, tần suất âm tiết trong từ điển tự sửa, từ ghép 2–3
//  âm tiết với 1–2 từ vừa gõ trước (ngữ cảnh bên trái), và — chỉ như tín hiệu phụ có
//  trần — tần suất các từ / cụm có nghĩa người dùng hay gõ. Thuần Foundation.
//
//  Các phần đã tách theo trách nhiệm:
//  - `PersonalUsage.swift`: mô hình tần suất từ / cụm cá nhân.
//  - `TypoCorrector+Thresholds.swift`: trọng số và bảng ngưỡng GĐ1–GĐ21.
//  - `TypoCorrector+Diacritics.swift`: tiện ích dấu tiếng Việt & `isDominatedBase`.
//  - `TypoCorrector+RealWordHabit.swift`: sửa từ có thật theo thói quen cụm.
//

import Foundation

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
    /// Có sửa cả chữ CÓ THẬT theo thói quen cụm không (cài đặt "Sửa từ có thật theo thói
    /// quen", xem `realWordPhraseCorrection`).
    public var realWordHabitCorrection: Bool = true
    /// Bảng cặp âm tiết liền nhau trên văn bản thật (`BigramTable`), đọc lười một lần mỗi lần
    /// xếp hạng; mặc định rỗng (mọi cặp "không biết").
    public var bigrams: () -> BigramTable
    /// Cặp phím thô → chữ người gõ đã xác nhận ≥ 3 lần, không bị hoàn tác (sổ lỗi gõ cá
    /// nhân); `CommitPolicy.evaluate` dùng trước khi xếp hạng. Mặc định rỗng.
    public var trustedTypos: TrustedTypoPairs = .empty

    public init(
      frequency: @escaping (String) -> Int,
      containsPhrase: @escaping ([String]) -> Bool,
      personal: PersonalUsage = .empty,
      phraseFrequency: (([String]) -> Int)? = nil,
      isPhrasePrefix: @escaping ([String]) -> Bool = { _ in false },
      adjacentKeyCorrection: Bool = true,
      realWordHabitCorrection: Bool = true,
      bigrams: @escaping () -> BigramTable = { .empty },
      trustedTypos: TrustedTypoPairs = .empty
    ) {
      self.bigrams = bigrams
      self.trustedTypos = trustedTypos
      self.adjacentKeyCorrection = adjacentKeyCorrection
      self.realWordHabitCorrection = realWordHabitCorrection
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
    /// Cùng các từ ngay trước tạo thành tiền tố của một cụm dài hơn (cụm đang mở, chưa trọn):
    /// "quan" sau "không" (→ "không quan trọng").
    public var opensPhrase = false
    /// Độ gắn cặp âm tiết với từ kề (PMI, bit, tổng hai bên khi sửa ngược, đã kẹp): dương =
    /// hay đi cùng nhau trên Wikipedia, âm = hiếm hơn ngẫu nhiên hoặc vắng hẳn dù cả hai đều
    /// phổ biến, 0 = không biết.
    public var pairScore: Double = 0
    /// Cặp [từ trước + ứng viên] là kết hợp quen trên Wikipedia dù không có trong từ điển cụm
    /// (`isCorpusCollocation`: "tôi không", "trị của"): đủ làm bằng chứng ngữ cảnh cho sửa phỏng
    /// đoán, nhưng không phải "khớp cụm" ở các nhánh tiếng Anh và sửa ngược.
    public var corpusCollocation = false
    /// Cặp / cụm [các từ trước + ứng viên] là cụm người dùng hay gõ — thói quen cá nhân đạt
    /// `personalEvidenceMinCount` lần (đường gõ xuôi): bằng chứng ngữ cảnh cho sửa phỏng đoán như
    /// `corpusCollocation` (thuật ngữ nghề nghiệp mà từ điển cụm và Wikipedia không có), nhưng
    /// không phải "khớp cụm" ở các nhánh tiếng Anh và sửa ngược.
    public var personalCollocation = false
    /// Cách đọc khác của một sửa rẻ không bằng chứng (bản thêm dấu của sửa lỗi kép một nửa, cách
    /// đọc phím kề / gõ sót chữ), được nâng lên vì hợp ngữ cảnh hơn hẳn
    /// (`CommitPolicy.resolvingHalfFix`, `TypoCorrector.halfFixPromoteBits`).
    public var markedByContext = false
    /// Sửa phỏng đoán không có bằng chứng ngữ cảnh mà không có đối thủ: xếp hạng gộp cả ba tầng
    /// cho nó hơn mọi ứng viên khác ít nhất `uncontestedGuessGap` / `uncontestedInsertGap`
    /// (`CommitPolicy.uncontestedGuess`, `nooikj` → "nội", `labgf` → "làng").
    public var uncontested = false

    /// Có bằng chứng ngữ cảnh: khớp cụm từ điển, kết hợp quen trên Wikipedia, cụm người dùng hay
    /// gõ, hoặc bản thêm dấu hợp ngữ cảnh hơn hẳn bản sửa một nửa.
    public var hasContextEvidence: Bool {
      context >= .bigram || corpusCollocation || personalCollocation || markedByContext
    }

    /// Được tự áp ở những nhánh chỉ cho sửa "an toàn": sửa tất định (gõ lặp phím, chính tả
    /// phụ âm đầu) hay bỏ phím đúp dấu mũ, sửa phỏng đoán bất kỳ (bỏ / đảo / chèn phím,
    /// phím kề) đã khớp cụm với ngữ cảnh trái (`có` + `hteer` → "thể"), hoặc sửa phỏng đoán
    /// không có đối thủ (`uncontested`).
    public var isAutoApplicable: Bool {
      edit.isSafeWithoutContext || hasContextEvidence || uncontested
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

    /// Dựng bản kết quả mới giữ nguyên `originalIsWord`.
    func with(candidates: [Candidate]? = nil, isConfident: Bool) -> Result {
      var out = Result(candidates: candidates ?? self.candidates, isConfident: isConfident)
      out.originalIsWord = originalIsWord
      return out
    }
  }

  /// Điểm so cách biệt của `uncontested` (như `isConfident` với ứng viên chưa khớp cụm).
  static func uncontestedScore(_ c: Candidate) -> Double {
    (c.confidenceScore ?? c.score) + c.phraseFrequencyBonus + pairBonus(c.pairScore)
  }

  /// `r` với ứng viên đầu đánh dấu `uncontested` và chắc chắn, khi nó là sửa phỏng đoán một bước
  /// (`KeySpaceCorrector.Edit.isGuessEdit`) không có bằng chứng ngữ cảnh, không ứng viên nào có bằng chứng,
  /// và hơn hạng nhì ít nhất cách biệt của loại sửa (ứng viên duy nhất: đủ phổ biến). `nil` nếu không.
  /// `allowsRepeatPlus`: cả lỗi kép `repeatPlus` khi bước thứ hai chỉ thêm dấu vào chữ bỏ phím lặp
  /// (`khhach` → "khách", `bietts` → "biết"), cách biệt `uncontestedRepeatMarkGap`, xem
  /// `CommitPolicy.uncontestedGuess`.
  /// `original`: chữ người gõ thấy trước khi sửa, để so thanh (`uncontestedToneChangeGap`).
  static func markingUncontested(
    _ r: Result, allowsRepeatPlus: Bool = false, original: String? = nil
  ) -> Result? {
    guard let top = r.best, top.edit.isGuessEdit || allowsRepeatPlus && top.edit == .repeatPlus,
          !top.hasContextEvidence,
          !r.candidates.contains(where: \.hasContextEvidence)
    else { return nil }
    if r.candidates.count >= 2 {
      // Gõ trượt sau phím dấu (`donjk` → "dọn"): cách biệt riêng, nhỏ hơn chèn phím (GĐ21).
      let gap = top.edit == .repeatPlus
        ? uncontestedRepeatMarkGap
        : (top.edit.requiresContext || top.edit == .dropAdjacentExtra
          ? (changesTypedTone(top.word, original: original)
            ? uncontestedToneChangeGap
            : (top.edit == .dropAdjacentExtra ? uncontestedAdjacentExtraGap : uncontestedInsertGap))
          : (top.edit == .swapAdjacent
            ? uncontestedSwapGap
            : (top.edit == .dropNeighborExtra ? uncontestedNeighborExtraGap : uncontestedGuessGap)))
      guard uncontestedScore(top) - uncontestedScore(r.candidates[1]) >= gap else { return nil }
    } else {
      guard top.zipf >= uncontestedSoleMinZipf else { return nil }
    }
    var marked = top
    marked.uncontested = true
    return r.with(candidates: [marked] + r.candidates.dropFirst(), isConfident: true)
  }

  /// Độ hợp ngữ cảnh của một ứng viên, bit: log₂ P(ứng viên | từ trước) trừ hằng số =
  /// tần suất (Zipf × log₂10) + độ gắn cặp với từ trước (PMI, 0 khi không biết). Khi xếp hạng có
  /// từ sau (sửa ngược), `pairScore` là tổng độ gắn hai phía đã kẹp, nên đây là độ hợp hai bên.
  static func contextualBits(_ c: Candidate) -> Double {
    c.zipf * 3.321928094887362 + c.pairScore
  }

  /// Phần điểm cộng từ độ gắn cặp (chỉ bằng chứng dương: cặp vắng không trừ điểm).
  static func pairBonus(_ pairScore: Double) -> Double {
    pairWeight * max(0, pairScore - pairFloorBits)
  }

  // MARK: - API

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
    reusingBasic basic: [(word: String, edit: KeySpaceCorrector.Edit)]? = nil,
    knownOriginal: String? = nil
  ) -> Result {
    let (typed, original) = KeySpaceCorrector.typedVariantsWithOriginal(
      keys: keys, method: method, env: env, extended: extended,
      includeAdjacentKey: lookup.adjacentKeyCorrection, reusingBasic: basic,
      knownOriginal: knownOriginal)
    var result = rank(
      typedVariants: typed, leftContext: leftContext, rightContext: rightContext, lookup: lookup)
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
    // Dựng bảng tiền tố DP ngữ cảnh MỘT lần cho cả tần suất thật lẫn tần suất sàn (100):
    // tần suất cụm (Wikipedia) chỉ đổi thứ tự giữa hai cụm cùng hợp lệ ("hải quân" / "hải quan"),
    // không một mình bật tự sửa.
    let phraseEvaluator = PhraseSegmenter.ContextGainEvaluator(
      context: context, phraseFrequency: lookup.phraseFrequency)
    // Chỉ số từ vựng của từ kề, tra một lần cho mọi ứng viên.
    let bigrams = lookup.bigrams()
    let prevIndex = bigrams.isEmpty ? nil : context.last.flatMap(bigrams.vocabularyIndex(of:))
    let nextIndex = bigrams.isEmpty ? nil : right.first.flatMap(bigrams.vocabularyIndex(of:))
    let prevCount = prevIndex.map { Double(bigrams.unigramCount($0)) } ?? 0
    let hasPairLookup = prevIndex != nil || nextIndex != nil
    let hasPersonalPhrases = lookup.personal.hasPhrases
    let hasPersonalWords = lookup.personal.hasWords
    let contextKeys = hasPersonalPhrases ? context.map(VietnameseSyllableKey.lookupKey) : []
    let rightKey = hasPersonalPhrases ? right.first.map(VietnameseSyllableKey.lookupKey) : nil
    let needsWordKey = hasPairLookup || hasPersonalWords || (hasPersonalPhrases && (!contextKeys.isEmpty || rightKey != nil))

    /// (độ gắn đã kẹp, kết hợp quen với từ trước — chỉ ở đường gõ xuôi).
    func pairEvidence(forWordKey wordKey: String) -> (bits: Double, collocation: Bool) {
      guard hasPairLookup, let w = bigrams.vocabularyIndex(forCanonicalKey: wordKey)
      else { return (0, false) }
      var bits = 0.0
      var collocation = false
      if let prevIndex {
        let a = bigrams.association(prevIndex, w)
        bits += a.score
        if right.isEmpty, case .present(_, let count) = a, count >= collocationMinCount,
           prevCount > 0, Double(count) / prevCount >= collocationMinShare {
          collocation = true
        }
      }
      if let nextIndex { bits += bigrams.association(w, nextIndex).score }
      return (min(pairMaxBits, max(pairMinBits, bits)), collocation)
    }

    var seen: Set<String> = []
    seen.reserveCapacity(typedVariants.count)
    var scored: [Candidate] = []
    scored.reserveCapacity(typedVariants.count)
    for (rawWord, edit) in typedVariants {
      let word = rawWord.nfcLowercased
      guard !word.isEmpty, seen.insert(word).inserted else { continue }
      let freq = lookup.frequency(word)
      guard freq > 0 else { continue }

      let zipf = Double(freq) / 100
      var score = editWeight(edit) + frequencyWeight * zipf
      var match = ContextMatch.none
      /// Phần điểm không tính vào độ chắc chắn: cụm đang mở (tiền tố), tần suất cụm (cộng
      /// lại có điều kiện qua `phraseFrequencyBonus`), và cụm cá nhân chưa đủ ngưỡng thói quen.
      var orderingOnly = 0.0
      var phraseFrequencyBonus = 0.0
      var opensPhrase = false
      var personalCollocation = false
      // Điểm biên khi chia cụm [ngữ cảnh + ứng viên] (xem `PhraseSegmenter`).
      let seg = phraseEvaluator.gain(of: word, before: right, phraseFrequency: lookup.phraseFrequency)
      if seg.fullGain > 1e-9 || seg.floorGain > 1e-9 {
        score += seg.fullGain
        phraseFrequencyBonus = max(0, seg.fullGain - seg.floorGain)
        orderingOnly = seg.fullGain - seg.floorGain
        if seg.floorGain >= PhraseSegmenter.minimumMatchGain, seg.floorPhraseLength >= 2 {
          match = seg.floorPhraseLength >= 3 ? .trigram : .bigram
        }
      } else if right.isEmpty, let prev = context.last, lookup.isPhrasePrefix([prev, word]) {
        score += openPhraseBonus
        orderingOnly = openPhraseBonus
        opensPhrase = true
      }

      let wordKey = needsWordKey ? VietnameseSyllableKey.lookupKey(word) : ""

      // Tín hiệu cụm cá nhân: không cộng dồn bigram + trigram (trigram là tập con của bigram);
      // cụm dài hơn chỉ cộng thưởng độ đặc hiệu khi bản thân cụm dài đạt ngưỡng thói quen.
      // Dưới `realWordMinPersonalCount` (3 lần): chỉ đổi thứ tự (`orderingOnly`); từ ≥ 3 lần
      // mới đóng góp độ tin cậy để phá thế hoà giữa hai ứng viên hợp lệ theo thói quen thật.
      if hasPersonalPhrases {
        if right.isEmpty, !contextKeys.isEmpty {
          let counts = lookup.personal.contextPhraseCounts(contextKeys: contextKeys, wordKey: wordKey)
          let effectiveCount = max(counts.bi, counts.tri, counts.quad)
          if effectiveCount > 0 {
            let longerBonus: Double = counts.quad >= realWordMinPersonalCount
              ? 0.5 : (counts.tri >= realWordMinPersonalCount ? 0.3 : 0.0)
            let bonus = min(personalPhraseCap, 0.5 * log2(1 + Double(effectiveCount)) + longerBonus)
            score += bonus
            if effectiveCount < realWordMinPersonalCount {
              orderingOnly += bonus
            }
            if match == .none { match = .personalPhrase }
            personalCollocation = effectiveCount >= personalEvidenceMinCount
          }
        } else if let nextKey = rightKey, match >= .bigram {
          // Sửa ngược: chỉ cho thói quen cá nhân phân định giữa các ứng viên ĐÃ khớp cụm từ điển
          // với từ sau (không tự dựng sửa ngược nếu không có cụm từ điển).
          let biCount = lookup.personal.phraseCount(key1: wordKey, key2: nextKey)
          let triCount = contextKeys.last.map {
            lookup.personal.phraseCount(key1: $0, key2: wordKey, key3: nextKey)
          } ?? 0
          let effectiveCount = max(biCount, triCount)
          if effectiveCount > 0 {
            let bonus = min(personalPhraseCap, 0.5 * log2(1 + Double(effectiveCount)))
            score += bonus
            if effectiveCount < realWordMinPersonalCount {
              orderingOnly += bonus
            }
          }
        }
      }

      let confidenceScore = score - orderingOnly
      // Độ gắn cặp âm tiết: chỉ cộng cho ứng viên chưa khớp cụm từ điển (với cụm, tần suất cụm
      // đã xếp thứ tự và thói quen người dùng phân định); vào độ chắc chắn qua `isConfident`.
      let (pairScore, collocation) = hasPairLookup ? pairEvidence(forWordKey: wordKey) : (0.0, false)
      if match < .bigram { score += pairBonus(pairScore) }
      if hasPersonalWords {
        let wordCount = lookup.personal.wordCount(forCanonicalKey: wordKey)
        if wordCount > 0 {
          score += min(personalWordCap, 0.2 * log2(1 + Double(wordCount)))
        }
      }
      scored.append(Candidate(
        word: word, edit: edit, context: match, zipf: zipf, score: score,
        confidenceScore: confidenceScore, phraseFrequencyBonus: phraseFrequencyBonus,
        opensPhrase: opensPhrase, pairScore: pairScore, corpusCollocation: collocation,
        personalCollocation: personalCollocation))
    }

    scored.sort {
      if abs($0.score - $1.score) > 1e-9 { return $0.score > $1.score }
      if $0.edit != $1.edit { return $0.edit < $1.edit }
      return $0.word < $1.word
    }
    return Result(candidates: scored, isConfident: isConfident(scored))
  }

  /// `r` với `candidate` đưa lên đầu, độ chắc chắn tính lại theo thứ tự mới.
  /// `overruled`: ứng viên đã bị bằng chứng ngữ cảnh gạt đi, không còn là đối thủ khi tính độ
  /// chắc chắn (xem `CommitPolicy.typoRanking`).
  static func promoting(
    _ candidate: Candidate, in r: Result, overruled: (Candidate) -> Bool = { _ in false }
  ) -> Result {
    var candidates = r.candidates.filter { $0.word != candidate.word }
    candidates.insert(candidate, at: 0)
    return r.with(candidates: candidates, isConfident: isConfident(candidates, overruled: overruled))
  }

  /// `r` mà không tự áp gì (bỏ dở): giữ thứ tự ứng viên để gợi ý.
  static func abstaining(_ r: Result) -> Result {
    r.with(isConfident: false)
  }

  /// `r` với độ chắc chắn tính lại theo cách biệt nới `evidenceConfidenceMargin` đối với các
  /// ứng viên không có bằng chứng ngữ cảnh và không phải sửa an toàn (xem `CommitPolicy.typoRanking`).
  static func relaxingEvidenceMargin(_ r: Result) -> Result {
    r.with(isConfident: isConfident(r.candidates, evidenceMargin: evidenceConfidenceMargin))
  }

  /// Đối thủ không được cản một sửa khác: lỗi kép "gõ lặp + sót chữ" (`repeatInsert`) không có
  /// bằng chứng ngữ cảnh (GĐ16).
  static func isQuietRival(_ c: Candidate) -> Bool {
    c.edit == .repeatInsert && !c.hasContextEvidence
  }

  private static func isConfident(
    _ ranked: [Candidate], overruled: (Candidate) -> Bool = { _ in false },
    evidenceMargin: Double = confidenceMargin
  ) -> Bool {
    guard let top = ranked.first else { return false }
    // Sửa phỏng đoán (chèn phím dấu, phím kề) chỉ chắc khi khớp cụm với ngữ cảnh.
    if top.edit.requiresContext, !top.hasContextEvidence { return false }
    if ranked.count >= 2 {
      // Hai ứng viên cùng khớp cụm: so ở mức sàn (bỏ tần suất cụm); chỉ một bên khớp cụm
      // thì tần suất cụm của nó là bằng chứng thật, được tính.
      func base(_ c: Candidate, against other: Candidate) -> Double {
        let bothPhrase = c.context >= .bigram && other.context >= .bigram
        let score = c.confidenceScore ?? c.score
        // Hai cụm cùng hợp lệ: độ gắn cặp chỉ phân định khi cụm kia hầu như không ai viết
        // (`weakPhrasePairBits`: "dân số" / "danh số") — Wikipedia lệch về văn viết, nên cụm
        // hợp lệ mà ít gặp ở đó ("lịch sự", "hải quan") vẫn để thói quen người dùng quyết.
        if bothPhrase {
          guard other.pairScore <= weakPhrasePairBits else { return score }
          return score + pairWeight * max(0, c.pairScore - other.pairScore - phrasePairGapBits)
        }
        // Ứng viên đã khớp cụm: điểm cụm đã là bằng chứng ngữ cảnh, không cộng độ gắn cặp nữa.
        return score + c.phraseFrequencyBonus + (c.context >= .bigram ? 0 : pairBonus(c.pairScore))
      }
      return ranked.dropFirst().allSatisfy { other in
        overruled(other)
          // Lỗi kép "gõ lặp + sót chữ" không có bằng chứng ngữ cảnh không làm hạng nhất bớt chắc:
          // nó chỉ để sửa khi hợp cụm (`qann` + `taam` → "quan tâm"), còn không thì là nhiễu
          // (`cuss` vẫn thành "cứ"). Câu thật (trước bộ lọc chữ chèn): đúng 14.939 → 14.954, ca
          // đúng thành bỏ sót 36 → 25 (GĐ16).
          || isQuietRival(other)
          || isDominatedBase(other, by: top)
          || base(top, against: other) - base(other, against: top)
            >= (top.hasContextEvidence && !other.hasContextEvidence && !other.edit.isSafeWithoutContext
                ? evidenceMargin : confidenceMargin)
      }
    }
    if top.edit.isSafeWithoutContext || top.hasContextEvidence { return true }
    return top.zipf >= singleCandidateMinZipf
  }
}
