//
//  TypoCorrector+RealWordHabit.swift
//  VKeyCore
//
//  Sửa chữ CÓ THẬT lạc cụm theo cụm thói quen cá nhân (`tương` + `tuwju` "tựu" → "tự").
//

import Foundation

extension TypoCorrector {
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
    let wordLen = word.count
    let wordKeyLen = wordKey.count
    guard habitual.contains(where: { cand in
      let candKey = VietnameseSyllableKey.lookupKey(cand)
      guard candKey != wordKey, markSignature(cand) == marks else { return false }
      if abs(cand.count - wordLen) <= 2 && StringDistance.levenshtein(cand, word) <= 2 {
        return true
      }
      return abs(candKey.count - wordKeyLen) <= 2 && StringDistance.levenshtein(candKey, wordKey) <= 2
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
    let contextKeys = context.map(VietnameseSyllableKey.lookupKey)
    let bestCounts = lookup.personal.contextPhraseCounts(
      contextKeys: contextKeys, wordKey: VietnameseSyllableKey.lookupKey(best.word))
    let habit = max(bestCounts.bi, bestCounts.tri, bestCounts.quad)
    let origCounts = lookup.personal.contextPhraseCounts(
      contextKeys: contextKeys, wordKey: wordKey)
    guard habit >= realWordMinPersonalCount, habit > max(origCounts.bi, origCounts.tri, origCounts.quad)
    else { return nil }
    return best
  }
}
