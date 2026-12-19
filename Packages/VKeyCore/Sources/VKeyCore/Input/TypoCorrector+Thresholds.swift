//
//  TypoCorrector+Thresholds.swift
//  VKeyCore
//
//  Bảng trọng số và các hằng số ngưỡng đo đạc (GĐ1–GĐ21) cho `TypoCorrector` và `CommitPolicy`.
//

import Foundation

extension TypoCorrector {
  // MARK: - Trọng số & Ngưỡng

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
    case .dropNeighborExtra: return dropNeighborExtraWeight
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
  /// Điểm loại sửa `dropNeighborExtra` (bỏ phím thừa kề phím chữ ngay trước, GĐ22): bằng
  /// `dropKey` — loại này chỉ có cách biệt không đối thủ riêng. Đo GĐ22 trên câu thật (nền 15.496
  /// đúng / 352 sai): −1,0 làm nó thành đối thủ của sửa phím kề / đảo phím (`oonb` → "ông" mất,
  /// 44 ca đúng → bỏ sót), cách biệt 0,25 / 0,5 / 0,75 → 15.647 / 368, 15.636 / 362, 15.617 / 357.
  public static let dropNeighborExtraWeight = -1.5
  /// Cách biệt sửa không đối thủ của `dropNeighborExtra` (thay `uncontestedGuessGap` 1,5 của
  /// `dropKey`). Đo GĐ22, trọng số −1,5, kèm ngoại lệ dạng viết tắt do gõ trượt
  /// (`isAbbreviationOnlyByNeighborSlip`) và phím dấu trước nguyên âm (`thjam`), câu thật đúng /
  /// sai: 0,75 → 15.794 / 357, 1,0 → 15.734 / 356, 1,1 → 15.707 / 355, **1,25 → 15.679 / 353**;
  /// bộ tổng hợp và bộ cụm không đổi. Ca sai thêm ở 1,25: `thái` + `bveen` → "bền thái".
  public static let uncontestedNeighborExtraGap = 1.25
  /// Phím thô dạng viết tắt chỉ vì phím thứ hai gõ trượt (`lkusc` → "lúc", `nmos` → "nó") chỉ được
  /// sửa khi chữ ra phổ biến ít nhất chừng này (Zipf): viết tắt "chữ đầu + cả từ" khi chat
  /// (`gvien` "giáo viên") cũng có dạng ấy và ra chữ hiếm ("gien" 3,35). GĐ22: không có điều kiện
  /// này `keep-viết-tắt` đổi 13 → 16.
  public static let neighborSlipAbbreviationMinZipf = 4.5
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
  /// 3,0. GĐ22 nâng 3,5: sổ lỗi gõ có `nass` (máy "nas"/NAS) → "ná" (Zipf 3,46) ba lần và
  /// `nawngff` → "nằng" (3,10); câu thật, bộ tổng hợp, bộ cụm vẫn không đổi một ca.
  public static let toneEscapeMinZipf = 3.5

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
}
