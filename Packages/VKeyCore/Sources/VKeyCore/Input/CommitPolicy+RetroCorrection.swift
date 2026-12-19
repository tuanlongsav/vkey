//
//  CommitPolicy+RetroCorrection.swift
//  VKeyCore
//
//  Sửa ngược 2 từ theo ngữ cảnh phải (`retroCorrection`): xét lại từ trước (chữ thô hỏng hoặc
//  chữ vkey vừa tự sửa lúc xuống từ) khi từ sau vừa xuống.
//

import Foundation

extension CommitPolicy {
  /// Sửa ngược theo cụm: từ trước (`previous`, đã xuống bằng Space, KHÔNG phải âm tiết có
  /// thật, hoặc là chữ vkey vừa tự sửa từ phím thô không có thật — `autoCorrected`) được thay
  /// bằng một cách sửa của nó khi cách sửa đó cùng cụm với `current` — chữ cuối của từ đang
  /// xuống ngay sau nó. Trả chữ thay (đã khớp hoa/thường theo chữ trên màn hình), `nil` khi
  /// không sửa.
  ///
  /// Chỉ sửa khi đủ mọi điều kiện: kiểm chính tả và tự sửa khi xuống từ đang bật; phím thô
  /// của từ trước đúng hình dạng tự sửa, không nằm trong "Chữ không tự sửa", không phải từ
  /// tiếng Anh, chữ đầu không do người gõ viết hoa (tên riêng); chữ gõ ra từ phím thô đó không
  /// phải âm tiết thật; `current` là âm tiết của từ điển tự sửa; và xếp hạng với từ sau làm
  /// ngữ cảnh phải (`TypoCorrector.rank(rightContext:)`) chắc chắn, ứng viên đầu cùng cụm với
  /// từ sau — hoặc ứng viên đầu là sửa phỏng đoán không có đối thủ (`uncontestedGuess`, thường
  /// là chữ đầu câu: `cos` + `nhaf` → "có nhà"). Điều kiện gửi (không `axDirect`, không terminal, cùng app, ngữ cảnh chưa bị cắt)
  /// do bên gọi kiểm.
  public static func retroCorrection(
    previous: LeftContext.PreviousWord,
    current: String,
    method: TypingMethods,
    env: TypingEnvironment,
    config: SpellDecisionConfig,
    exceptions: @autoclosure () -> Set<String>,
    lookup: () -> TypoCorrector.Lookup,
    isEnglishWord: (String) -> Bool
  ) -> String? {
    let raw = previous.rawKeys
    guard config.spellCheckEnabled, config.autoTypoCorrection, config.autoApplyTypoCorrection,
          allowsTypoCorrection(rawInput: raw, method: method, suppressed: false, exceptions: exceptions()),
          !firstLetterUserCapitalized(
            rawInput: raw, autoCapitalized: previous.firstLetterAutoCapitalized),
          !isEnglishWord(raw.lowercased()),
          // Chữ vkey tự sửa ra ("mayy" → "may") trùng từ tiếng Anh thì không phải người gõ chữ
          // tiếng Anh: vẫn được xét lại ("mayy bay" → "máy bay").
          previous.autoCorrected || !isEnglishWord(previous.shown.lowercased())
    else { return nil }

    let replayEnv = replayEnvironment(from: env)
    let rawChars = Array(raw)
    let typer = KeySpaceCorrector.PrefixTyper(rawChars, method: method, env: replayEnv)
    let typed = typer.original
    // Chữ trên màn hình có thật chỉ được xét lại khi đó là chữ vkey vừa tự sửa.
    guard !env.isRealSyllable(typed.nfcDictionaryToken),
          previous.autoCorrected || !env.isRealSyllable(previous.shown.nfcDictionaryToken)
    else { return nil }

    let table = lookup()
    let next = current.nfcDictionaryToken
    guard !next.isEmpty, table.frequency(next) > 0 else { return nil }

    // Cả ba tầng biến thể (cơ bản, mở rộng, sâu): từ sau đã gõ là bằng chứng cụm.
    let cache = KeySpaceCorrector.VariantCache(
      chars: rawChars, method: method, includeAdjacentKey: table.adjacentKeyCorrection)
    let (variants, _) = KeySpaceCorrector.typedVariantsWithOriginal(
      keys: raw, method: method, env: replayEnv, extended: true,
      includeAdjacentKey: table.adjacentKeyCorrection, knownOriginal: typed, typer: typer, cache: cache)
    let deepVariants = KeySpaceCorrector.typedDeepVariants(
      keys: raw, method: method, env: replayEnv, includeAdjacentKey: table.adjacentKeyCorrection,
      original: typed, excluding: Set(variants.map(\.word)), typer: typer, cache: cache)
    var ranked = TypoCorrector.rank(
      typedVariants: variants + deepVariants, leftContext: previous.contextBefore,
      rightContext: next, lookup: table)
    let typedLower = typed.nfcLowercased
    ranked.originalIsWord = table.frequency(typedLower) > TypoCorrector.floorFrequency
    guard !ranked.originalIsWord else { return nil }

    let shownLower = previous.shown.nfcLowercased
    let isTeenCodeK = KeySpaceCorrector.looksLikeTeenCodeK(raw, method: method)

    // Bước 1: lựa chọn ban đầu (cụm từ điển với từ sau hoặc sửa phỏng đoán không đối thủ).
    var accepted = initialRetroCandidate(
      ranked: ranked, variants: variants, raw: raw, method: method,
      replayEnv: replayEnv, typed: typed, shownLower: shownLower)

    // Bước 2: hậu kiểm ngữ cảnh hai bên cho chữ thô (GĐ13) hoặc chữ đã tự sửa (GĐ11/14/15/18).
    var rivalOverride = false
    var recheckOverride = false
    if !previous.autoCorrected {
      if let a = accepted, a.context >= .bigram, !isTeenCodeK,
         let rival = bestRawRetroRival(against: a, in: ranked.candidates, typedLower: typedLower) {
        accepted = rival
        rivalOverride = true
      }
    } else if let shownCandidate = ranked.candidates.first(where: { $0.word == shownLower }) {
      resolveAutoCorrectedRetro(
        accepted: &accepted,
        recheckOverride: &recheckOverride,
        shownCandidate: shownCandidate,
        candidates: ranked.candidates,
        typedLower: typedLower,
        isTeenCodeK: isTeenCodeK)
    }

    guard let best = accepted, best.word != typedLower,
          best.word != shownLower,
          // Tiếng lóng đuôi `k` (`hok`, `bik`): sửa ngược theo một sửa phỏng đoán chỉ khi cách sửa
          // cùng cụm với từ sau (`chok` + `anh` → "cho anh"), không theo sửa không có đối thủ.
          // Chặn cả nhánh cụm thì câu thật mất thêm 2 ca đúng mà dò 324 tổ hợp teen-code + từ
          // sau (`em hok có`, `tôi thik lắm`…) không tổ hợp nào bị đổi (GĐ10). Ứng viên thắng cụm
          // nhờ độ gắn hai bên (`rivalOverride`), hay thắng chữ đã tự sửa (`recheckOverride`), đã đủ
          // bằng chứng ngữ cảnh.
          rivalOverride || recheckOverride || best.context >= .bigram
            || best.edit.isDeterministic || !isTeenCodeK
    else { return nil }
    return MacroExpander.matchCase(of: previous.shown, to: best.word)
  }

  /// Bước 1 của `retroCorrection`: ứng viên cùng cụm với từ sau; hoặc sửa phỏng đoán không có
  /// đối thủ (`uncontestedGuess`, thường là chữ đầu câu mà lúc xuống từ chưa có ngữ cảnh).
  /// Cũng xét lại chữ vkey đã tự sửa (`kamf` → "càm", rồi `owr` → "làm ở", GĐ8).
  private static func initialRetroCandidate(
    ranked: TypoCorrector.Result,
    variants: [(word: String, edit: KeySpaceCorrector.Edit)],
    raw: String,
    method: TypingMethods,
    replayEnv: TypingEnvironment,
    typed: String,
    shownLower: String
  ) -> TypoCorrector.Candidate? {
    if ranked.isConfident, let best = ranked.best, best.context >= .bigram {
      return best
    }
    var accepted = uncontestedGuess(
      ranked, staged: .empty, rawInput: raw, method: method, env: replayEnv, original: typed,
      halfFixes: variants.filter { $0.edit.isRepeatedKey }.map(\.word))?.best
    // Sửa phỏng đoán dễ nhầm sang cách đọc khác khi chưa có từ sau (`repeatPlus`, `adjacentKey`,
    // `dropKey`) trùng đúng chữ vkey đã tự sửa lúc xuống từ: không phải cách sửa mới, coi như
    // chưa nhận gì để các luật xét lại theo ngữ cảnh hai bên còn đổi được (`moiss` → "mọi", rồi
    // `bieets`: "mới biết"; `geen` → "yên", rồi `nhau`: "bên nhau"; `nhgir` → "nhỉ", rồi `hocj`:
    // "nghỉ học"; `dropNeighborExtra` là `dropKey` phân loại lại nên cũng vậy, GĐ22). Các sửa bảo
    // toàn cấu trúc chữ (`dropAdjacentExtra`, `swapAdjacent`, `insertMark`) giữ nguyên để tránh
    // Nhánh 3 phá vỡ chữ đúng.
    if let a = accepted,
       (a.edit == .repeatPlus || a.edit == .adjacentKey || a.edit == .dropKey
         || a.edit == .dropNeighborExtra),
       a.word == shownLower {
      accepted = nil
    }
    return accepted
  }

  /// Bước 2a (chữ thô, GĐ13): cụm từ điển đã chọn nhường ứng viên hợp ngữ cảnh hai bên hơn hẳn
  /// nhờ độ gắn với hai từ bên cạnh ("vào thành" thay "cao thành"; "cho người" thay "con người").
  private static func bestRawRetroRival(
    against accepted: TypoCorrector.Candidate,
    in candidates: [TypoCorrector.Candidate],
    typedLower: String
  ) -> TypoCorrector.Candidate? {
    let acceptedBits = TypoCorrector.contextualBits(accepted)
    return bestContextualCandidate(in: candidates) { c in
      c.word != accepted.word && c.word != typedLower
        && TypoCorrector.contextualBits(c) - acceptedBits >= TypoCorrector.retroRivalBits
        && c.pairScore - accepted.pairScore >= TypoCorrector.retroRivalPairBits
    }
  }

  /// Bước 2b (chữ vkey đã tự sửa ở Space trước, GĐ11/14/15/18):
  /// - Luật giữ: chữ đã sửa vẫn hợp ngữ cảnh hai bên hơn cách sửa ngược → giữ (`accepted = nil`).
  /// - Nâng sửa một nửa: chưa nhận ứng viên nào → nâng sang bản thêm dấu hơn ≥ 4 bit.
  /// - Xét lại tổng quát: chưa nhận ứng viên nào → thay bằng ứng viên hợp ngữ cảnh hai bên hơn hẳn.
  /// - Nâng `repeatInsert`: sửa một nửa chưa nhận ứng viên nào → thay bằng `repeatInsert` hơn ≥ 6 bit.
  private static func resolveAutoCorrectedRetro(
    accepted: inout TypoCorrector.Candidate?,
    recheckOverride: inout Bool,
    shownCandidate: TypoCorrector.Candidate,
    candidates: [TypoCorrector.Candidate],
    typedLower: String,
    isTeenCodeK: Bool
  ) {
    let shownBits = TypoCorrector.contextualBits(shownCandidate)
    let shownIsHalfFix = shownCandidate.edit.isHalfFix

    // Nhánh 1: Chữ vkey đã tự sửa lúc xuống từ mà, xét cả từ trước lẫn từ sau, vẫn hợp ngữ cảnh
    // hơn hẳn cách sửa ngược: giữ nguyên (sửa trọn cần 1 bit GĐ18, sửa một nửa cần 4 bit GĐ11).
    // Khi đã có ứng viên từ bước 1 (`accepted != nil`), chỉ giữ hoặc nhận nó — không rơi sang
    // các nhánh xét lại bên dưới (vốn chỉ dành cho trường hợp bước 1 chưa nhận gì).
    if let a = accepted {
      if shownBits - TypoCorrector.contextualBits(a)
           >= (shownIsHalfFix ? TypoCorrector.retroKeepCorrectionBits : TypoCorrector.retroKeepFullCorrectionBits) {
        accepted = nil
      }
      return
    }

    // Nhánh 2: Sửa một nửa lỗi kép (`chhi` → "chi", rồi `nhaf` → "chỉ nhà", GĐ11).
    if shownIsHalfFix,
       let marked = bestContextualCandidate(
         in: candidates,
         where: { TypoCorrector.addsOnlyMarks($0.word, to: shownCandidate.word) }),
       TypoCorrector.contextualBits(marked) - shownBits >= TypoCorrector.retroHalfFixUpgradeBits {
      accepted = marked
      return
    }

    guard !isTeenCodeK else { return }

    // Nhánh 3: Xét lại chữ đã tự sửa theo ngữ cảnh hai bên (`laixx suaats` → "lãi suất",
    // `lamff cachs` → "làm cách", GĐ14/15).
    if let better = bestContextualCandidate(in: candidates, where: { c in
         c.word != shownCandidate.word && c.word != typedLower
           && !(shownIsHalfFix && c.edit.isDoubleFix)
       }) {
      let bitsGap = TypoCorrector.contextualBits(better) - shownBits
      if bitsGap >= TypoCorrector.retroRecheckBits
          || (bitsGap >= TypoCorrector.retroRecheckLowBits
              && better.pairScore - shownCandidate.pairScore >= TypoCorrector.retroRecheckPairBits) {
        accepted = better
        recheckOverride = true
        return
      }
    }

    // Nhánh 4: Sửa một nửa nhường "gõ lặp + sót chữ" (`repeatInsert`) khi từ sau xác nhận mạnh
    // (`hhi nawm` → "hai năm", `gaa ddinhf` → "gia đình", GĐ18).
    if shownIsHalfFix,
       let insert = bestContextualCandidate(
         in: candidates,
         where: { $0.edit == .repeatInsert && $0.word != typedLower }),
       TypoCorrector.contextualBits(insert) - shownBits >= TypoCorrector.retroRepeatInsertBits,
       insert.pairScore - shownCandidate.pairScore >= TypoCorrector.retroRepeatInsertPairBits {
      accepted = insert
      recheckOverride = true
    }
  }
}
