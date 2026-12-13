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
/// cục bộ). Tần suất từ đơn chỉ đổi thứ tự ứng viên; cụm có nghĩa người dùng gõ nhiều
/// (`≥ TypoCorrector.realWordMinPersonalCount`) mới đóng góp độ tin cậy để phá thế hoà
/// giữa hai ứng viên hợp lệ theo đúng thói quen.
public struct PersonalUsage: Equatable, Sendable {
  /// Âm tiết (chữ thường, NFC) → số lần.
  public var words: [String: Int] {
    didSet { canonicalWords = Self.buildCanonicalWords(words) }
  }
  /// Cụm 2–4 âm tiết cách nhau một dấu cách (chữ thường, NFC) → số lần.
  public var phrases: [String: Int] {
    didSet { rebuildPhraseIndexes() }
  }
  /// Âm tiết (NFC) → các âm tiết người dùng gõ ngay sau nó ≥ `TypoCorrector.realWordMinPersonalCount`
  /// lần (cụm 2 âm tiết).
  public private(set) var habitualNext: [String: [String]] = [:]

  /// Chỉ mục theo khoá chuẩn không phân biệt dấu cũ/mới (`hòa` ≡ `hoà`, `khỏe` ≡ `khoẻ`):
  /// cộng dồn các biến thể cùng âm tiết / cùng cụm để không phân mảnh thói quen.
  private var canonicalWords: [String: Int] = [:]
  private var canonicalPhrases: [String: Int] = [:]
  private var canonicalHabitualNext: [String: [String]] = [:]

  public init(words: [String: Int] = [:], phrases: [String: Int] = [:]) {
    self.words = words
    self.phrases = phrases
    self.canonicalWords = Self.buildCanonicalWords(words)
    rebuildPhraseIndexes()
  }

  /// Số lần gõ âm tiết (không phân biệt dấu cũ/mới, hoa/thường, NFC/NFD).
  public func wordCount(_ word: String) -> Int {
    let key = VietnameseSyllableKey.lookupKey(word)
    guard !key.isEmpty else { return 0 }
    return canonicalWords[key] ?? 0
  }

  /// Số lần gõ cụm 2–4 âm tiết (không phân biệt dấu cũ/mới, hoa/thường, NFC/NFD).
  public func phraseCount(_ words: [String]) -> Int {
    guard words.count >= 2 else { return 0 }
    let key = VietnameseSyllableKey.phraseLookupKey(words)
    guard !key.isEmpty else { return 0 }
    return canonicalPhrases[key] ?? 0
  }

  /// Các âm tiết người dùng hay gõ ngay sau `prev` (≥ `realWordMinPersonalCount` lần),
  /// tra không phân biệt dấu cũ/mới.
  public func habitualNextWords(after prev: String) -> [String]? {
    let key = VietnameseSyllableKey.lookupKey(prev)
    guard !key.isEmpty else { return nil }
    return canonicalHabitualNext[key]
  }

  private mutating func rebuildPhraseIndexes() {
    var canonPhrases: [String: Int] = [:]
    canonPhrases.reserveCapacity(phrases.count)
    var bigramDisplayByCanon: [String: (firstKey: String, firstDisplay: String, secondDisplay: String, bestCount: Int)] = [:]
    bigramDisplayByCanon.reserveCapacity(phrases.count / 2)
    var exactNext: [String: Set<String>] = [:]
    var keyCache: [Substring: String] = [:]
    keyCache.reserveCapacity(min(4096, phrases.count))
    var partKeys: [String] = []
    partKeys.reserveCapacity(4)
    var rawParts: [Substring] = []
    rawParts.reserveCapacity(4)

    for (phrase, count) in phrases where count > 0 {
      partKeys.removeAll(keepingCapacity: true)
      rawParts.removeAll(keepingCapacity: true)
      for raw in phrase.split(separator: " ") {
        let key: String
        if let cached = keyCache[raw] {
          key = cached
        } else {
          let computed = VietnameseSyllableKey.lookupKey(raw)
          keyCache[raw] = computed
          key = computed
        }
        if !key.isEmpty {
          partKeys.append(key)
          rawParts.append(raw)
        }
      }
      guard partKeys.count >= 2 else { continue }

      var canonKey = partKeys[0]
      for i in 1..<partKeys.count {
        canonKey.append(" ")
        canonKey.append(partKeys[i])
      }
      canonPhrases[canonKey, default: 0] += count

      if partKeys.count == 2 {
        let firstKey = partKeys[0]
        let firstDisplay = String(rawParts[0]).nfcDictionaryToken
        let secondDisplay = String(rawParts[1]).nfcDictionaryToken
        if let existing = bigramDisplayByCanon[canonKey] {
          if count > existing.bestCount
            || (count == existing.bestCount
                && (secondDisplay < existing.secondDisplay
                    || (secondDisplay == existing.secondDisplay && firstDisplay < existing.firstDisplay))) {
            bigramDisplayByCanon[canonKey] = (firstKey, firstDisplay, secondDisplay, count)
          }
        } else {
          bigramDisplayByCanon[canonKey] = (firstKey, firstDisplay, secondDisplay, count)
        }
        if count >= TypoCorrector.realWordMinPersonalCount {
          exactNext[firstDisplay, default: []].insert(secondDisplay)
        }
      }
    }

    var canonNext: [String: Set<String>] = [:]
    for (canonKey, info) in bigramDisplayByCanon {
      if (canonPhrases[canonKey] ?? 0) >= TypoCorrector.realWordMinPersonalCount {
        canonNext[info.firstKey, default: []].insert(info.secondDisplay)
        exactNext[info.firstDisplay, default: []].insert(info.secondDisplay)
      }
    }

    self.canonicalPhrases = canonPhrases
    self.canonicalHabitualNext = canonNext.mapValues { $0.sorted() }
    self.habitualNext = exactNext.mapValues { $0.sorted() }
  }

  private static func buildCanonicalWords(_ words: [String: Int]) -> [String: Int] {
    var out: [String: Int] = [:]
    out.reserveCapacity(words.count)
    for (word, count) in words where count > 0 {
      let key = VietnameseSyllableKey.lookupKey(word)
      guard !key.isEmpty else { continue }
      out[key, default: 0] += count
    }
    return out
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
    // Gõ dấu xong ngón trượt sang phím kề: hay gặp hơn thừa một phím bất kỳ.
    case .dropAdjacentExtra: return dropAdjacentExtraWeight
    // Đảo phím dễ sinh chữ mất dấu (VNI `a2`↔ huỷ thanh) mà tần suất lại cao.
    case .swapAdjacent: return -2.0
    case .adjacentKey: return -2.0
    // Tầng sâu: chỉ tự áp khi khớp cụm (`requiresContext`); hai bước sửa phạt nặng hơn.
    case .insertKey: return -1.5
    case .repeatPlus: return -2.0
    // Gõ lặp + sót chữ: hai bước, phạt nặng hơn `repeatPlus` (xem `repeatInsertWeight`).
    case .repeatInsert: return repeatInsertWeight
    // Bỏ dấu mũ / nét đ gõ đúp: hay gặp khi gõ thừa nguyên âm, nhưng cũng là cách gõ dấu.
    case .dropDoubledMark: return -1.0
    }
  }

  /// Điểm loại sửa `dropAdjacentExtra` (bỏ phím thừa kề phím dấu ngay trước); sửa không đối thủ
  /// của loại này chỉ cần cách biệt `uncontestedInsertGap`. Đo GĐ10 trên câu thật (các loại lỗi cũ
  /// đúng / sai ca, nền 12.675 / 524; loại mới `extraMark` + `retro-extraMark` đúng / sai, nền
  /// 1.868 / 11): phím kề phím TRƯỚC HOẶC SAU bất kỳ, −1,0 → 12.704 / 547 (đối thủ của sửa đảo
  /// phím / phím kề được nâng: `avf` → "à", `nios` → "nó"); như thế, −1,5 → 12.740 / 530; chỉ sau
  /// phím dấu, −1,5 → 12.675 / 524, 1.946 / 11; **chỉ sau phím dấu, −1,0 → 12.674 / 524, 2.034 / 9**.
  public static let dropAdjacentExtraWeight = -1.0
  public static let frequencyWeight = 0.6          // mỗi đơn vị Zipf
  /// Số từ ngữ cảnh tối đa dùng để chia cụm (cụm dài nhất 4 âm tiết = 3 từ trước + ứng viên).
  public static let contextWords = PhraseSegmenter.maxPhraseLength - 1
  /// Ứng viên cùng từ ngay trước tạo thành tiền tố của một cụm dài hơn (cụm đang mở, chưa
  /// trọn): cộng nhẹ, không tính là khớp cụm.
  public static let openPhraseBonus = 0.5
  /// Trần thưởng cụm cá nhân (2.0 = đúng một cụm 2 âm tiết chuẩn của `PhraseSegmenter`):
  /// `0.5 × log2(1 + count)` đạt 1.0 ở 3 lần, 1.5 ở 7 lần, chạm trần 2.0 ở 15 lần — đủ để
  /// thói quen rõ rệt thắng cả cách biệt `collapseRun` (−1.0) vs `dropDuplicate` (0) khi
  /// người dùng hay gõ cụm đó, nhưng không bao giờ áp đảo nhiều lớp lỗi.
  public static let personalPhraseCap = 2.0
  public static let personalWordCap = 0.6
  /// Cách biệt điểm tối thiểu giữa hạng 1 và hạng 2 để coi là chắc chắn.
  public static let confidenceMargin = 1.0
  /// Cách biệt đủ ở `relaxingEvidenceMargin`: hạng 1 là sửa phỏng đoán có bằng chứng ngữ cảnh,
  /// đối thủ là sửa phỏng đoán không có bằng chứng. Đo trên câu thật (GĐ7, trước luật đầu câu;
  /// nấc 1,0 / 0,75 / 0,5 / 0,25 / 0): đúng 58,7 / 59,4 / 59,8 / 60,2 / 60,4%, sai 3,86 / 3,90 /
  /// 3,92 / 3,94 / 3,98%.
  public static let evidenceConfidenceMargin = 0.5
  /// Mức sàn tần suất của từ điển tự sửa (Zipf 1.0 × 100) — âm tiết không có dữ liệu tần suất.
  public static let floorFrequency = 100
  /// Ứng viên duy nhất từ sửa không phải phím trùng: cần Zipf tối thiểu này (hoặc khớp ngữ cảnh).
  public static let singleCandidateMinZipf = 3.0
  /// Sửa chữ có thật theo thói quen: cụm sửa phải được người dùng gõ ít nhất chừng này lần
  /// (điểm `MeaningfulUsageModel` đã suy giảm theo tuần).
  public static let realWordMinPersonalCount = 3
  /// Cụm cá nhân (điểm `MeaningfulUsageModel`, đã suy giảm theo tuần) đạt chừng này lần thì là
  /// bằng chứng ngữ cảnh cho sửa phỏng đoán (`Candidate.personalCollocation`). Đo GĐ10 trên bộ cá
  /// nhân hai máy (thói quen bật, đúng % / sai ca; nền 6.9: mac 83,2 / 55, air 74,0 / 86) và chế độ
  /// lệch (ca máy này, thói quen máy kia; sai + keep-cụm đổi, nền 75 / 104): 3 lần → mac 90,2 / 47,
  /// air 80,0 / 73, lệch 75 / 105 · 4 → 88,4 / 47, 76,8 / 82, 75 / 105 · **5 → 85,9 / 50, 75,4 / 82,
  /// lệch 75 / 104** · 8 → 83,9 / 54, 74,1 / 84, 75 / 104. Từ 4 lần trở xuống, thói quen máy kia
  /// bắt đầu sửa sai ("của" + `phps` → "phó", không phải "pháp").
  public static let personalEvidenceMinCount = 5
  /// Độ gắn cặp âm tiết (PMI trên Wikipedia, `BigramTable`) được kẹp vào [min, max] bit.
  public static let pairMinBits = -6.0
  public static let pairMaxBits = 10.0
  /// Chỉ phần PMI trên mức này mới được cộng điểm: cặp ngẫu nhiên giữa hai chữ phổ biến
  /// ("của ông", "phân ban") quanh 0–3 bit, cụm thật ("quốc gia", "máy bay") từ 5 bit trở lên.
  public static let pairFloorBits = 3.0
  /// Điểm cộng cho mỗi bit PMI trên `pairFloorBits`.
  public static let pairWeight = 0.3
  /// Hai ứng viên cùng khớp cụm: độ gắn cặp chỉ góp vào độ chắc chắn khi cặp yếu hơn không quá
  /// `weakPhrasePairBits` (hiếm hơn ngẫu nhiên 4 lần) và cặp kia hơn nó ít nhất `phrasePairGapBits`.
  public static let weakPhrasePairBits = -2.0
  public static let phrasePairGapBits = 4.0

  /// Kết hợp quen trên Wikipedia: cặp đếm được ít nhất `collocationMinCount` lần và chiếm ít
  /// nhất `collocationMinShare` số lần xuất hiện của từ trước (P(ứng viên | từ trước)).
  public static let collocationMinCount = 100
  public static let collocationMinShare = 0.003

  /// Sửa rẻ không có bằng chứng ngữ cảnh (chính tả phụ âm đầu `koong` → "công", bỏ đúp dấu mũ
  /// `naanj` → "nạn") nhường cho ứng viên có bằng chứng ngữ cảnh ("mình không", "dám nhận") khi
  /// cặp âm tiết với từ trước của ứng viên đó hơn ít nhất chừng này bit.
  public static let cheapFixOverruleGapBits = 1.0
  /// Chính tả phụ âm đầu không bằng chứng ngữ cảnh (`kaf` → "cà") bị bỏ dở khi một phím kề / chữ
  /// bị sót / phím thừa kề phím dấu cho chữ kém hợp ngữ cảnh (`contextualBits`) không quá chừng này
  /// bit ("là") (`CommitPolicy.tieredRanking`, GĐ12). Câu thật: 1 / 3 bit cho sai 533 → 506 / 503,
  /// không mất ca đúng nào; chữ thô bị bỏ dở vẫn được sửa ngược theo từ sau.
  public static let initialSpellingRivalBits = 3.0
  /// Sửa lặp phím không dấu / ít dấu, không có bằng chứng ngữ cảnh ("cũng" + `noii` → "noi"),
  /// mà bản thêm dấu ("nói") phổ biến hơn ít nhất chừng này (Zipf): bỏ dở thay vì sửa một nửa.
  /// Đo trên câu thật: 2,0 / 1,5 / 1,0 cho sai chung 7,0 / 6,2 / 5,5% và mất 1 / 3 / 10 ca gõ lặp
  /// phím thuần (xuôi); thêm tiêu chí cặp âm tiết (chênh ≥ 2 bit) mất thêm 61 ca lặp phím thuần.
  public static let halfFixAbstainZipfGap = 1.5

  /// Sửa một nửa lỗi kép (bỏ phím lặp / nửa cặp dấu mũ, không bằng chứng ngữ cảnh) mà bản
  /// thêm dấu của đúng chữ đó hợp ngữ cảnh hơn ít nhất chừng này bit (`contextualBits`, tức
  /// khả năng gấp đôi): bỏ dở (`CommitPolicy.resolvingHalfFix`). Lỗi kép hiếm hơn lặp phím
  /// thuần, nên chênh ít hơn thế thì bản sửa một nửa vẫn đáng tin hơn. GĐ7 chọn 2 bit (đo khi
  /// chưa nới cách biệt; nấc 0 / 0,5 / 1 / 2: sai 3,08 / 3,26 / 3,48 / 3,86%). GĐ9 đo lại trên
  /// nền 6.8 cùng các luật đối thủ dưới đây (câu thật đúng / sai ca, lỗi kép xuôi sai %, bộ tổng
  /// hợp `dup-lạc-cụm` đúng / 839): 2 bit → 12.687 / 595, 11,0%, 831 · **1 bit → 12.675 / 524,
  /// 8,6%, 803** · 0,5 bit → 12.667 / 487, 7,2%, 788 · 0 bit (không luật đối thủ) → 12.698 / 532,
  /// 7,0%, 778.
  public static let halfFixAbstainBits = 1.0
  /// Bản thêm dấu có bằng chứng ngữ cảnh đã thắng sửa một nửa (`TypoCorrector.isDominatedBase`)
  /// mà còn đối thủ KHÔNG bằng chứng ngữ cảnh: đối thủ kém hợp ngữ cảnh hơn ít nhất chừng này bit
  /// không chặn độ chắc chắn nữa (`sự hùng cũng` + `noii`: "nói", không phải "nơi"). Chỉ khi phím
  /// thô có ít nhất `relaxedRepeatPlusMinKeys` phím (`cco` để nguyên). Đo GĐ9 (câu thật đúng /
  /// sai ca): 2 bit → 12.675 / 524 · 3 bit → 12.665 / 522.
  public static let dominantMarkedRivalBits = 2.0
  /// Sửa rẻ không bằng chứng ngữ cảnh (bỏ phím lặp / nửa cặp dấu mũ, chính tả phụ âm đầu) mà một
  /// cách đọc khác của cùng phím thô hợp ngữ cảnh hơn ít nhất chừng này bit: bỏ dở
  /// (`CommitPolicy.resolvingHalfFix`). Cách đọc khác: gõ trượt phím kề (`lajj` → "lại", không
  /// phải "lạ"), gõ sót một chữ (`cim` → "chim", `naanj` → "nhận"). Đo GĐ9 (câu thật đúng / sai
  /// ca): 1 bit → 12.665 / 517 · **2 bit → 12.675 / 524** · 3 bit → 12.680 / 538.
  public static let halfFixRivalAbstainBits = 2.0
  /// …hơn ít nhất chừng này bit (gấp 16 lần) VÀ gắn với từ trước ít nhất
  /// `halfFixPromoteMinPairBits` (PMI): sửa luôn thành bản thêm dấu (`Candidate.markedByContext`).
  public static let halfFixPromoteBits = 4.0
  public static let halfFixPromoteMinPairBits = 1.0
  /// Bỏ phím lặp đã khớp cụm mà bản thêm dấu của đúng chữ đó, có bằng chứng ngữ cảnh, hợp ngữ cảnh
  /// hơn ít nhất chừng này bit: sửa thành bản thêm dấu (`gia` + `ddinnh` → "đình", `CommitPolicy
  /// .promotingMarkedOverPhraseRepeat`). GĐ17, câu thật (nền đúng / sai 14.964 / 393): 4 bit →
  /// 14.970 / 387 (7 ca sai thành đúng, 1 ca đúng thành sai); tổng hợp sai 71 → 51.
  public static let phraseRepeatMarkedBits = 4.0
  /// Sửa một nửa không bằng chứng (bỏ phím lặp) mà một cách đọc "gõ lặp + sót chữ" (`repeatInsert`)
  /// có bằng chứng ngữ cảnh hợp ngữ cảnh hơn ít nhất chừng này bit và gắn với từ trước ≥
  /// `halfFixPromoteMinPairBits`: sửa thành nó (`CommitPolicy.resolvingHalfFix`; `ggia` → "gian"
  /// sau "khoảng thời"). GĐ17, câu thật kèm `phraseRepeatMarkedBits` (đúng / sai, ca đúng thành sai):
  /// 6 bit → 14.977 / 379, 5 · **8 bit → 14.979 / 379, 1**; tổng hợp sai 37 ở cả hai.
  public static let repeatInsertRivalPromoteBits = 8.0
  /// Sửa ngược (`CommitPolicy.retroCorrection`) không thay chữ vkey đã tự sửa lúc xuống từ khi chữ
  /// đó hợp ngữ cảnh hai bên hơn cách sửa ngược ít nhất chừng này bit (`contextualBits`, cặp với
  /// từ trước + từ sau): `cuua` → "của" rồi `tooi` giữ "của tôi", không thành "vua tôi". GĐ11, câu
  /// thật (nền đúng / sai 14.801 / 533 ca): **4 bit → 14.817 / 517**; bộ tổng hợp, bộ cụm, bộ cá nhân
  /// không đổi. Mô phỏng (ước tính, không đo) trên vết xếp hạng sửa ngược (ca chặn đúng / ca chặn nhầm): 2 bit → 20 / 1 ·
  /// 3 bit → 18 / 1 · 4 bit → 16 / 0 · 6 bit → 14 / 0.
  public static let retroKeepCorrectionBits = 4.0
  /// Sửa ngược thay chữ vkey đã sửa MỘT NỬA lúc xuống từ (bỏ phím lặp / nửa cặp dấu mũ: `chhi` →
  /// "chi") bằng bản thêm dấu của đúng chữ đó khi bản ấy hợp ngữ cảnh hai bên hơn ít nhất chừng
  /// này bit, dù không thành cụm từ điển (`CommitPolicy.retroCorrection`; `chhi` rồi `nhaf` → "chỉ
  /// nhà"). GĐ11, câu thật sau `retroKeepCorrectionBits` (đúng / sai 14.817 / 517): **4 bit →
  /// 14.832 / 502**, một ca gõ lặp thuần bị đổi sai (`biieen` rồi `daif` → "biển dài"); các bộ khác
  /// không đổi. Mô phỏng (ước tính, không đo; ca sửa đúng / ca làm hỏng): 3 bit → 19 / 5 · 4 bit → 17 / 1 · 5 bit → 10 / 0.
  public static let retroHalfFixUpgradeBits = 4.0
  /// Sửa ngược trên chữ thô đã chọn một cụm từ điển (`context >= .bigram`) mà một ứng viên khác
  /// hợp ngữ cảnh hai bên hơn ≥ chừng này bit (`contextualBits`) và gắn với hai từ bên cạnh hơn ≥
  /// `retroRivalPairBits` (`pairScore`): lấy ứng viên đó (`nhooif ddaapj vaoo` + `thanhf` → "vào thành",
  /// không phải "cao thành"; `laay beenhj coh` + `nguwowif` → "cho người", không phải "con người"). Câu thật (nền `main`
  /// `ddaced4`): đúng 14.832 → 14.842, sai 472 → 462 (13 ca sai thành đúng, 3 ca đúng thành sai:
  /// "tư trang", "bao thư", "lập cập"); bộ tổng hợp, bộ cụm, bộ cá nhân không đổi ca nào. Các nấc
  /// đã đo (bit, độ gắn → đúng / sai): 1, 2 → 14.837 / 467; 2, 1,5 → 14.842 / 462; 2, 3 →
  /// 14.841 / 463; 3, 2 → 14.840 / 464; cả chữ đã tự sửa (2, 1,5) → 14.838 / 466 (GĐ13).
  public static let retroRivalBits = 2.0
  /// Phần độ gắn hai bên của luật `retroRivalBits`: không có nó, ứng viên chỉ hơn nhờ phổ biến
  /// ("có", "là", "chất") đè cụm đúng ("cái gì", "lập cập").
  public static let retroRivalPairBits = 1.5
  /// Chữ vkey đã tự sửa lúc xuống từ mà sửa ngược không nhận ứng viên nào: một ứng viên khác hợp
  /// ngữ cảnh hai bên (`contextualBits`) hơn chữ đó ≥ chừng này bit thì thay (`laixx` → "lại", rồi
  /// `suaats`: "lãi suất"; `kkeet` → "kể", rồi `thucs`: "kết thúc"). Chiều ngược của
  /// `retroKeepCorrectionBits`. Trừ khi chữ đã sửa chỉ là bỏ phím lặp còn ứng viên kia phải sửa thêm
  /// một bước (`repeatPlus`): bỏ phím lặp gần như luôn đúng ("chấp nhận cho trả", không "chi trả").
  /// Câu thật (nền `main` `a24b2d0`): đúng 14.842 → 14.872, sai 462 → 432 (32 ca sai thành đúng, 2
  /// ca đúng thành sai, cả hai ở "giả lả cười"); bộ tổng hợp sai 107 → 105; bộ cụm, bộ cá nhân không
  /// đổi ca nào. Nấc (đúng / sai câu thật): 3 → 14.873 / 431 (thêm một ca hại); 5 → 14.867 / 437; 6 →
  /// 14.866 / 438; lấy ứng viên đầu bảng thay vì ứng viên hợp hai bên nhất (2 và 4 bit) → 14.853 / 451
  /// (GĐ14).
  public static let retroRecheckBits = 4.0
  /// Nấc thấp của `retroRecheckBits`: ứng viên chỉ cần hơn chữ đã tự sửa ≥ chừng này bit
  /// (`contextualBits`) nếu riêng độ gắn với hai từ bên cạnh (`pairScore`) hơn ≥
  /// `retroRecheckPairBits`. Chữ đã sửa thường là chữ phổ biến hơn mà không hợp ngữ cảnh: `dddos` →
  /// "có", rồi `khoong`: "đó không"; `lamff` → "là", rồi `cachs`: "làm cách"; `ceets` → "kết", rồi
  /// `thif`: "chết thì". Câu thật (nền `main` `d98d724`): sai 432 → 421 (12 ca sai thành đúng, 1 ca
  /// đúng thành sai: "bị nạn vì" thành "bị hận vì"); bộ tổng hợp, bộ cụm, bộ cá nhân không đổi ca
  /// nào. Nấc (sai câu thật / ca hại): 0,5 + 3 → 419 / 1; 1 + 2,5 → 422 / 2; 1 + 4 → 423 / 0;
  /// 1,5 + 3 → 425 / 0 (GĐ15).
  public static let retroRecheckLowBits = 1.0
  /// Xem `retroRecheckLowBits`.
  public static let retroRecheckPairBits = 3.0
  /// Ngưỡng của `retroKeepCorrectionBits` khi chữ vkey đã tự sửa là một sửa TRỌN (không chỉ bỏ phím
  /// lặp hay nửa cặp dấu mũ): sửa ngược phải thua chữ đó ít nhất chừng này bit mới bị gạt. Chữ sửa
  /// trọn đã được chọn có ngữ cảnh trái; cụm từ điển với từ sau của một chữ hiếm hơn không đủ đè nó
  /// (`cuaa` → "của", rồi `minhf`: "của mình", không phải "cha mình"; `nayy` → "này", rồi `khoong`:
  /// "này không", không phải "hay không"). Câu thật (nền `main` `ec68c77`, đúng / sai 14.979 / 379):
  /// **1 bit → 14.985 / 373** (7 ca sai thành đúng, 1 ca đúng thành sai: "mặt tái mét" thành "tại
  /// mét"); 1,5 bit → 14.984 / 374 (6 / 1). Bộ tổng hợp, bộ cụm không đổi ca nào. Sửa một nửa giữ 4 bit:
  /// mô phỏng (không đo) hạ cả nó thì thêm ca hỏng ("rộn ràng" + `nngay` + `hooij` giữ "ngay", không
  /// thành "ngày hội") (GĐ18).
  public static let retroKeepFullCorrectionBits = 1.0
  /// Chữ vkey chỉ bỏ phím lặp / nửa cặp dấu mũ lúc xuống từ (`hhi` → "hi", `gaa` → "ga") được sửa
  /// ngược thành cách đọc "gõ lặp + sót chữ" (`KeySpaceCorrector.Edit.repeatInsert`) hợp ngữ cảnh hai
  /// bên (`contextualBits`) hơn ít nhất chừng này bit, với độ gắn hai bên (`pairScore`) không kém
  /// hơn `retroRepeatInsertPairBits` (`hhi` rồi `nawm` → "hai năm", `ronng` rồi `mootj` → "trong một",
  /// `uung` rồi `quanh` → "xung quanh"). Câu thật (nền `main` `ec68c77`, đúng / sai 14.979 / 379):
  /// **6 bit, độ gắn ≥ 0 → 14.995 / 363** (16 ca sai thành đúng, không ca đúng nào thành sai); 5 bit,
  /// độ gắn ≥ 1 → 14.996 / 362 (nhưng ca hại gần nhất, "cô nào" thành "con nào", hơn ≈ 5,0 bit, nằm sát
  /// ngưỡng); 8 bit →
  /// 14.992 / 366. Bộ tổng hợp sai 37 → 32 (5 bit, ≥ 1: 31); bộ cụm không đổi (GĐ18).
  public static let retroRepeatInsertBits = 6.0
  /// Xem `retroRepeatInsertBits`: mô phỏng (không đo) không có nó thì "ụ chiến" thành "vụ chiến" (hơn
  /// 7,1 bit nhờ phổ biến, độ gắn hai bên kém 1,9).
  public static let retroRepeatInsertPairBits = 0.0
  /// Điểm loại sửa `repeatInsert` (bỏ phím gõ lặp + chèn chữ bị sót: `hhi` → "hai", `rongg`
  /// → "trong"). Thêm loại sửa này (GĐ16) đưa đáp án vào danh sách ứng viên ở 38 ca câu thật
  /// trước đó không thể sửa đúng. Câu thật (nền `main` `9c1ff29`: đúng 14.883, sai 421;
  /// đúng / sai, ca đúng thành sai): −2,0 → 14.955 / 400, 7; **−2,5 → 14.954 / 398, 1**; −3,0 →
  /// 14.939 / 398, 1 (cùng luật đối thủ không bằng chứng ở `isConfident`, chưa có bộ lọc chữ chèn
  /// của `KeySpaceCorrector.typedDeepVariants`). Bộ tổng hợp sai: −2,0 → 62, −2,5 → 72, −3,0 → 91
  /// (nền 116). Thêm bộ lọc chữ chèn, −2,5: câu thật 14.964 / 393, 1; tổng hợp sai 71.
  public static let repeatInsertWeight = -2.5
  /// Phím lặp ở phụ âm đầu (`KeySpaceCorrector.hasDoubledInitialConsonant`: `ttre`, `llam`) chắc
  /// chắn là lỗi, nên ở `CommitPolicy.resolvingHalfFix` bản thêm dấu được nâng mà không cần gắn với
  /// từ trước khi: hợp ngữ cảnh hơn bản sửa một nửa ít nhất `doubledInitialPromoteBits`, hơn MỌI
  /// ứng viên khác ít nhất `doubledInitialRivalBits`, và bản sửa một nửa không phải chữ rất phổ biến
  /// (Zipf < `doubledInitialMaxHalfFixZipf`: gõ lặp thuần một chữ như "máy", "bao", "thi", "tai",
  /// "ma" vẫn là cách đọc dễ hơn — `đem` + `mmays` không thành "mấy", `cột` + `mma` không thành
  /// "mà"). Đo GĐ10 (câu thật đúng / sai ca, nền 12.675 / 524; tổng hợp sai, nền 107; cá nhân
  /// air bật sai, nền 86): 3 / 3 bit, không trần Zipf, cùng nhánh không đối thủ chưa giới hạn → 12.779
  /// / 531, 111, 88 · trần 5,9 + nhánh không đối thủ chỉ thêm dấu → 12.776 / 525, 108, 88 ·
  /// **trần 5,25 → 12.769 / 524, 107, 86** (mac bật đúng +18, air +17, không ca nào xấu đi).
  public static let doubledInitialPromoteBits = 3.0
  public static let doubledInitialRivalBits = 3.0
  public static let doubledInitialMaxHalfFixZipf = 5.25
  /// Bản lỗi kép (`repeatPlus`) chỉ được nới cách biệt (`relaxingEvidenceMargin`) khi phím thô
  /// có ít nhất chừng này phím: phím thô 3 phím (`cco`, `laa`) quá mơ hồ ("có" / "cho" / "cô").
  public static let relaxedRepeatPlusMinKeys = 4
  /// Bỏ phím dấu thanh Telex gõ đúp ở cuối (cách thoát dấu: `poss` → "pos") chỉ được tự áp khi
  /// chữ ra phổ biến tối thiểu chừng này (Zipf) hoặc có bằng chứng ngữ cảnh
  /// (`CommitPolicy.abstainingOnRareToneEscape`). Dữ liệu thật: `poss` (máy "pos") → "pó", `passs`
  /// → "pá" (Zipf 1,0, mức sàn). Đo GĐ10 trên nền 6.9, nấc 2,5 / 3,0 / 3,5: câu thật, bộ tổng hợp,
  /// bộ cụm không đổi một ca nào (ca gõ lặp phím dấu cuối trong bộ đo đều ra chữ phổ biến); chọn
  /// 3,0, cùng mức với `singleCandidateMinZipf` và chữ không dấu ở nhánh phím thô.
  public static let toneEscapeMinZipf = 3.0

  /// Sửa phỏng đoán không có bằng chứng ngữ cảnh được tự áp khi xếp hạng gộp cả ba tầng cho nó
  /// hơn mọi ứng viên khác ít nhất chừng này điểm (`uncontestedScore`): bỏ / đảo phím
  /// (`uncontestedGuessGap`), chèn phím dấu / phím kề / chèn chữ (`uncontestedInsertGap`, ở GĐ8
  /// bằng `confidenceMargin`: các sửa này vốn chỉ thiếu bằng chứng cụm). Đo trên câu thật (GĐ8, chưa có
  /// nhánh sửa ngược / VNI phím số / thắng sửa phỏng đoán tầng cơ bản; đúng % / sai ca; nền 59,9 / 656): bỏ-đảo / chèn 3 / 3 → 64,4 / 656 · 2 / 2 → 65,6 / 658 · 2 / 1 →
  /// 66,3 / 658 · 1,5 / 1,5 → 66,3 / 663 · **1,5 / 1 → 66,7 / 663** · 1,5 / 0,75 → 67,0 / 666 ·
  /// 1,5 / 0,5 → 67,2 / 680 · 1,25 / 1 → 67,0 / 667 · 1 / 1 → 67,4 / 676 (viết tắt bị đổi 13 → 16).
  public static let uncontestedGuessGap = 1.5
  /// Chèn phím dấu / phím kề / chèn chữ: GĐ8 đo 1,0 (bảng trên); GĐ20 hạ còn 0,75 kèm chặn đổi
  /// thanh đã gõ (`uncontestedToneChangeGap`). Câu thật (nền GĐ19 đúng / sai 15.203 / 357; ca bỏ
  /// sót thành đúng, ca thành sai), không chặn: 0,75 → 15.344 / 360, 141, 3 · 0,5 → 15.472 / 376,
  /// 270, 19 · 0,25 → 15.598 / 447, 398, 90. Có chặn: **0,75 → 15.338 / 358, 135, 1**; thêm điều
  /// kiện đứng đầu hợp ngữ cảnh hơn hạng nhì ≥ 0 / 1 / 2 / 2,5 bit (0,75: 123 / 115 / 111 / 105
  /// ca, vẫn 1–2 ca sai; 0,5: 237 / 218 / 207 / 199 ca, 8 / 7 / 6 / 4 ca sai) chỉ mất ca đúng. Ca sai còn lại: `mongr manh` + `dduwgs` → "đứng" (đáp án
  /// "đứt", phím kề), "đứng" phổ biến và hợp ngữ cảnh hơn.
  public static let uncontestedInsertGap = 0.75
  /// Cách biệt cho chèn phím mà chữ sửa mang thanh khác với thanh người gõ ĐÃ gõ (chữ gõ ra có
  /// dấu thanh): chèn thêm phím thanh thay mất thanh đã gõ (`lams` "lám" → "làm", đáp án "lắm"
  /// quên `w`; VNI `lam1`), ít khi là ý người gõ. Giữ mức cũ của `uncontestedInsertGap`.
  public static let uncontestedToneChangeGap = 1.0
  /// Cách biệt riêng cho đảo hai phím liền nhau (`anof` → "nào", `otoi` → "tôi"): hạng nhì của một
  /// chữ đảo phím thường là chữ bỏ phím đầu ("ào", "ôi"), hiếm hơn hẳn mà vẫn sát điểm vì bỏ phím
  /// phạt nhẹ hơn đảo phím. GĐ19, câu thật (nền đúng / sai 15.001 / 357; ca bỏ sót thành đúng, ca
  /// thành sai): 1 → 15.068 / 357, 67, 0 · 0,75 → 15.105 / 357, 104, 0 · 0,5 → 15.156 / 356, 154,
  /// 0 · **0,25 → 15.203 / 357, 201, 1** · 0 → 15.254 / 359, 252, 3. Bộ tổng hợp, bộ cụm, keep-câu
  /// không đổi ở mọi nấc. Bỏ phím (`dropKey`) giữ `uncontestedGuessGap`: 1,25 → 15.043 / 359, 1 →
  /// 15.090 / 371.
  public static let uncontestedSwapGap = 0.25
  /// Cách biệt cho lỗi kép `repeatPlus` mà bước thứ hai chỉ THÊM dấu vào chữ bỏ phím lặp
  /// (`markingUncontested(allowsRepeatPlus:)`, điều kiện ở `CommitPolicy.uncontestedGuess`): phím
  /// lặp là lỗi chắc chắn, câu hỏi chỉ còn là bước quên dấu, nên so như chèn phím dấu. GĐ10 chỉ cho
  /// phím lặp ở phụ âm đầu (`khhach` → "khách"); GĐ21 cho mọi vị trí (`bietts` → "biết", VNI
  /// `cacch` → "cách", `nhieuff` → "nhiều"). Câu thật (nền 15.338 / 358; ca bỏ sót thành đúng, ca
  /// đúng thành sai): 1 → 15.405 / 360, 69, 2 · 0,75 → 15.418 / 362, 84, 4 · 0,5 → 15.424 / 363, 91, 5;
  /// hai ca hại của nấc 1 qua sửa ngược, gỡ ở `CommitPolicy.retroCorrection` (chữ không đối thủ
  /// trùng chữ đang hiện, đo khi chỉ áp cho lỗi kép không ở phụ âm đầu): **1 → 15.407 / 358, 69,
  /// 0** · 0,75 → 2 ca hại còn lại (`hanngx` → "hàng", `veeef` → "vé"; đáp án "hãng", "về"). Áp cho
  /// mọi lỗi kép, cùng `uncontestedAdjacentExtraGap`: 15.438 / 357, thêm 1 ca sai thành đúng.
  public static let uncontestedRepeatMarkGap = 1.0
  /// Cách biệt cho bỏ phím thừa kề phím dấu thanh vừa gõ (`dropAdjacentExtra`: `bansd` → "bán",
  /// `thaayfd` → "thầy"): ngón trượt sau phím dấu là lỗi rõ hơn chèn phím. Trước GĐ21 dùng
  /// `uncontestedInsertGap`. Câu thật (nền 15.338 / 358): 0,5 → 15.362 / 358, 24 ca bỏ sót thành
  /// đúng · **0,25 → 15.368 / 358, 30**, không ca nào thành sai; mô phỏng dưới 0,25 thêm `chủ` +
  /// `aswn` → "án" (đáp án "ăn"). Đổi thanh đã gõ vẫn cần `uncontestedToneChangeGap`.
  public static let uncontestedAdjacentExtraGap = 0.25
  /// Ứng viên duy nhất (không có đối thủ nào) phải phổ biến tối thiểu chừng này (Zipf). Nấc 2,5
  /// không thêm ca nào, nấc 4 mất 22 ca đúng.
  public static let uncontestedSoleMinZipf = 3.0
  /// Chữ sửa không dấu chỉ được tự áp khi phím thô có ít nhất chừng này phím (`lol` → "lo").
  public static let uncontestedUnmarkedMinKeys = 4

  /// `word` mang thanh khác với thanh đã có trong chữ gõ ra `original` (`nil` / thanh ngang: không).
  static func changesTypedTone(_ word: String, original: String?) -> Bool {
    guard let original, let typed = toneMark(of: original) else { return false }
    return toneMark(of: word) != typed
  }

  /// Dấu thanh (dấu kết hợp Unicode) của một âm tiết, `nil` khi thanh ngang.
  static func toneMark(of word: String) -> Unicode.Scalar? {
    word.decomposedStringWithCanonicalMapping.unicodeScalars.first {
      [0x300, 0x301, 0x303, 0x309, 0x323].contains($0.value)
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
          : (top.edit == .swapAdjacent ? uncontestedSwapGap : uncontestedGuessGap))
      guard uncontestedScore(top) - uncontestedScore(r.candidates[1]) >= gap else { return nil }
    } else {
      guard top.zipf >= uncontestedSoleMinZipf else { return nil }
    }
    var marked = top
    marked.uncontested = true
    var out = Result(candidates: [marked] + r.candidates.dropFirst(), isConfident: true)
    out.originalIsWord = r.originalIsWord
    return out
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
    /// (độ gắn đã kẹp, kết hợp quen với từ trước — chỉ ở đường gõ xuôi).
    func pairEvidence(_ word: String) -> (bits: Double, collocation: Bool) {
      guard prevIndex != nil || nextIndex != nil,
            let w = bigrams.vocabularyIndex(of: word)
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

      // Tín hiệu cụm cá nhân: không cộng dồn bigram + trigram (trigram là tập con của bigram);
      // cụm dài hơn chỉ cộng thưởng độ đặc hiệu khi bản thân cụm dài đạt ngưỡng thói quen.
      // Dưới `realWordMinPersonalCount` (3 lần): chỉ đổi thứ tự (`orderingOnly`); từ ≥ 3 lần
      // mới đóng góp độ tin cậy để phá thế hoà giữa hai ứng viên hợp lệ theo thói quen thật.
      if right.isEmpty, let prev = context.last {
        let biCount = lookup.personal.phraseCount([prev, word])
        let triCount = context.count >= 2
          ? lookup.personal.phraseCount(Array(context.suffix(2)) + [word]) : 0
        let quadCount = context.count >= 3
          ? lookup.personal.phraseCount(context + [word]) : 0
        let effectiveCount = max(biCount, triCount, quadCount)
        if effectiveCount > 0 {
          let longerBonus: Double = quadCount >= realWordMinPersonalCount
            ? 0.5 : (triCount >= realWordMinPersonalCount ? 0.3 : 0.0)
          let bonus = min(personalPhraseCap, 0.5 * log2(1 + Double(effectiveCount)) + longerBonus)
          score += bonus
          if effectiveCount < realWordMinPersonalCount {
            orderingOnly += bonus
          }
          if match == .none { match = .personalPhrase }
          personalCollocation = effectiveCount >= personalEvidenceMinCount
        }
      } else if let next = right.first, match >= .bigram {
        // Sửa ngược: chỉ cho thói quen cá nhân phân định giữa các ứng viên ĐÃ khớp cụm từ điển
        // với từ sau (không tự dựng sửa ngược nếu không có cụm từ điển).
        let biCount = lookup.personal.phraseCount([word, next])
        let triCount = context.last.map { lookup.personal.phraseCount([$0, word, next]) } ?? 0
        let effectiveCount = max(biCount, triCount)
        if effectiveCount > 0 {
          let bonus = min(personalPhraseCap, 0.5 * log2(1 + Double(effectiveCount)))
          score += bonus
          if effectiveCount < realWordMinPersonalCount {
            orderingOnly += bonus
          }
        }
      }
      let confidenceScore = score - orderingOnly
      // Độ gắn cặp âm tiết: chỉ cộng cho ứng viên chưa khớp cụm từ điển (với cụm, tần suất cụm
      // đã xếp thứ tự và thói quen người dùng phân định); vào độ chắc chắn qua `isConfident`.
      let (pairScore, collocation) = pairEvidence(word)
      if match < .bigram { score += pairBonus(pairScore) }
      let wordCount = lookup.personal.wordCount(word)
      if wordCount > 0 {
        score += min(personalWordCap, 0.2 * log2(1 + Double(wordCount)))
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

  /// Sửa chữ CÓ THẬT theo cụm + thói quen (`tương` + `tuwju` "tựu" → "tự"). Chữ gõ ra
  /// (`original`) là âm tiết thật nên đường tự sửa thường không đụng tới; ở đây chỉ sửa khi đủ
  /// mọi điều kiện:
  /// - `original` không thành cụm từ điển với ngữ cảnh trái (cả cụm trọn lẫn cụm đang mở);
  /// - trong `ranked` (xếp hạng tầng cơ bản của cùng chuỗi phím, cùng ngữ cảnh) có ĐÚNG MỘT
  ///   ứng viên khác `original` khớp cụm từ điển (`context ≥ .bigram`), loại sửa không phải
  ///   phỏng đoán (`requiresContext`), giữ nguyên dấu thanh và dấu mũ / móc / trăng / đ của
  ///   `original` (`markSignature`);
  /// - người dùng đã gõ cụm của ứng viên ít nhất `realWordMinPersonalCount` lần, và nhiều hơn
  ///   số lần gõ cụm của `original` (lỗi gõ cũng được thống kê ghi lại).
  /// Trả `nil` khi không sửa; tắt cài đặt hay thiếu thống kê thì luôn `nil`.
  public static func realWordPhraseCorrection(
    original: String,
    ranked: () -> Result,
    leftContext: [String],
    lookup: Lookup
  ) -> Candidate? {
    guard lookup.realWordHabitCorrection else { return nil }
    let context = Array(leftContext.suffix(contextWords)).map(\.nfcLowercased)
    guard let prev = context.last,
          let habitual = lookup.personal.habitualNextWords(after: prev)
    else { return nil }
    let word = original.nfcLowercased
    guard !word.isEmpty else { return nil }
    let wordKey = VietnameseSyllableKey.lookupKey(word)
    // Tiền kiểm rẻ trước khi xếp hạng (chạy ở mọi phím Space sau một từ hay đứng đầu cụm):
    // có một từ quen sau `prev` cùng dấu và gần `word` (≤ 2 phép sửa chữ), và `word` chưa
    // thành cụm với ngữ cảnh.
    let marks = markSignature(word)
    guard habitual.contains(where: {
      let candKey = VietnameseSyllableKey.lookupKey($0)
      return candKey != wordKey
        && markSignature($0) == marks
        && (StringDistance.levenshtein($0, word) <= 2
            || StringDistance.levenshtein(candKey, wordKey) <= 2)
    }) else { return nil }
    func formsPhrase(_ w: String) -> Bool {
      lookup.phraseFrequency([prev, w]) > 0
        || (context.count >= 2 && lookup.phraseFrequency(Array(context.suffix(2)) + [w]) > 0)
        || (context.count >= 3 && lookup.phraseFrequency(context + [w]) > 0)
    }
    guard !formsPhrase(word),
          !lookup.isPhrasePrefix([prev, word]),
          !(context.count >= 2 && lookup.isPhrasePrefix(Array(context.suffix(2)) + [word]))
    else { return nil }
    // Cùng dấu thanh và dấu mũ / móc / trăng / đ: chỉ sửa phím chữ thừa hay lệch (`tựu` →
    // "tự"), không đổi dấu — "cho tối" ↔ "cho tôi" đều là chữ người ta chủ ý gõ.
    let phraseCandidates = ranked().candidates.filter {
      VietnameseSyllableKey.lookupKey($0.word) != wordKey
        && $0.context >= .bigram
        && !$0.edit.requiresContext
    }
    guard phraseCandidates.count == 1, let best = phraseCandidates.first,
          markSignature(best.word) == marks
    else { return nil }
    // Với chữ KHÔNG DẤU có thật (`markSignature == []`): chỉ sửa khi chữ gốc là âm tiết ít
    // gặp hơn hẳn chữ đích để tránh biến chữ phổ thông đầu mệnh đề (`công anh`, `công tay`)
    // thành cụm (`công an`, `công ty`).
    if marks.isEmpty {
      let origFreq = lookup.frequency(word)
      guard origFreq <= 450, best.zipf - Double(origFreq) / 100 >= 0.8 else { return nil }
    }
    func personalCount(_ w: String) -> Int {
      let bi = lookup.personal.phraseCount([prev, w])
      let tri = context.count >= 2
        ? lookup.personal.phraseCount(Array(context.suffix(2)) + [w]) : 0
      let quad = context.count >= 3
        ? lookup.personal.phraseCount(context + [w]) : 0
      return max(bi, tri, quad)
    }
    let habit = personalCount(best.word)
    guard habit >= realWordMinPersonalCount, habit > personalCount(word)
    else { return nil }
    return best
  }

  /// Dấu thanh + dấu mũ / móc / trăng (dấu kết hợp NFD, đã sắp) và số chữ `đ` của `word`.
  static func markSignature(_ word: String) -> [UInt32] {
    if word.utf8.allSatisfy({ $0 < 0x80 }) { return [] }
    var out: [UInt32] = []
    for scalar in word.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars {
      switch scalar.value {
      case 0x0300, 0x0301, 0x0303, 0x0309, 0x0323, 0x0302, 0x0306, 0x031B, 0x0111:
        out.append(scalar.value)
      default: break
      }
    }
    return out.sorted()
  }

  /// `base` chỉ là nửa đầu của cách sửa `top`: `base` bỏ phím lặp (hay nửa cặp dấu mũ) mà
  /// không thành cụm, không mở cụm với các từ trước; `top` là đúng chữ đó THÊM dấu (cùng chữ
  /// khi bỏ dấu, giữ mọi dấu của `base`) và có bằng chứng ngữ cảnh (khớp cụm từ điển, hay kết
  /// hợp quen trên Wikipedia mà `base` không có: `tôi` + `khongg` → "không"). Vd `lịch` + `ssuw`: "sư" (bỏ s
  /// lặp) so với "sử" (bỏ s lặp + quên phím hỏi, "lịch sử"). Phím lặp chắc chắn là lỗi, câu
  /// hỏi chỉ là có thêm một lỗi quên dấu nữa không, và cụm trả lời câu đó, nên `base` không
  /// phải đối thủ của `top`. Đổi dấu người gõ đã gõ ("mắt" → "mặt") thì không thuộc loại này.
  static func isDominatedBase(_ base: Candidate, by top: Candidate) -> Bool {
    guard top.context >= .bigram || (top.corpusCollocation && !base.corpusCollocation),
          base.context == .none, !base.opensPhrase,
          base.edit.isRepeatedKey || base.edit == .dropDoubledMark
    else { return false }
    return addsOnlyMarks(top.word, to: base.word)
  }

  /// `top` là đúng chữ `base` THÊM dấu: cùng chữ khi bỏ dấu, giữ mọi dấu của `base`, nhiều dấu
  /// hơn ("noi" → "nói", "sư" → "sử"; không phải "mắt" → "mặt").
  static func addsOnlyMarks(_ top: String, to base: String) -> Bool {
    guard base != top, base.vietnameseFolded == top.vietnameseFolded else { return false }
    let baseMarks = markSignature(base)
    var topMarks = markSignature(top)
    guard topMarks.count > baseMarks.count else { return false }
    for mark in baseMarks {
      guard let i = topMarks.firstIndex(of: mark) else { return false }
      topMarks.remove(at: i)
    }
    return true
  }

  /// `r` với `candidate` đưa lên đầu, độ chắc chắn tính lại theo thứ tự mới.
  /// `overruled`: ứng viên đã bị bằng chứng ngữ cảnh gạt đi, không còn là đối thủ khi tính độ
  /// chắc chắn (xem `CommitPolicy.typoRanking`).
  static func promoting(
    _ candidate: Candidate, in r: Result, overruled: (Candidate) -> Bool = { _ in false }
  ) -> Result {
    var candidates = r.candidates.filter { $0.word != candidate.word }
    candidates.insert(candidate, at: 0)
    var out = Result(candidates: candidates, isConfident: isConfident(candidates, overruled: overruled))
    out.originalIsWord = r.originalIsWord
    return out
  }

  /// `r` mà không tự áp gì (bỏ dở): giữ thứ tự ứng viên để gợi ý.
  static func abstaining(_ r: Result) -> Result {
    var out = Result(candidates: r.candidates, isConfident: false)
    out.originalIsWord = r.originalIsWord
    return out
  }

  /// `r` với độ chắc chắn tính lại theo cách biệt nới `evidenceConfidenceMargin` đối với các
  /// ứng viên không có bằng chứng ngữ cảnh và không phải sửa an toàn (xem `CommitPolicy.typoRanking`).
  static func relaxingEvidenceMargin(_ r: Result) -> Result {
    var out = Result(
      candidates: r.candidates, isConfident: isConfident(r.candidates, evidenceMargin: evidenceConfidenceMargin))
    out.originalIsWord = r.originalIsWord
    return out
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
