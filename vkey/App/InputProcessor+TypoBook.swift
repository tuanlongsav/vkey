//
//  InputProcessor+TypoBook.swift
//  vkey
//
//  Ghi ca bỏ sót / sửa sai vào sổ lỗi gõ (`TypoMissTracker` → `UsageStatistics`).
//

import Foundation
import VKeyCore

extension InputProcessor {
  /// Phím kết từ (trước `newWord`): chữ đang xuống có phải là chữ người gõ vừa sửa tay (sau ⌫)
  /// từ một chữ vkey bỏ sót / sửa sai không — có thì ghi vào sổ lỗi gõ.
  func resolveTypoMiss(rawKeys: String, final: String) {
    guard typoMiss.isArmed else { return }
    let outcome = typoMiss.resolve(rawKeys: rawKeys, final: final) {
      AutocorrectDictionary.shared.containsSyllable($0)
    }
    switch outcome {
    case .missed(let raw, let word):
      UsageStatistics.shared.recordTypoMissed(raw: raw, word: word)
    case .wrongCorrection(let raw, let corrected, let intended):
      UsageStatistics.shared.recordTypoWrongCorrection(raw: raw, corrected: corrected, intended: intended)
    case nil:
      break
    }
  }

  /// Phím Space vừa xuống một chữ hỏng (không phải âm tiết có thật) mà vkey giữ nguyên: theo
  /// dõi ⌫ + gõ lại. Chỉ khi bật thống kê, chữ được xét chính tả (`retroEligible`: bật kiểm chính
  /// tả, không "giữ nguyên từ", không vừa ⌫ hoàn tác, không trả tiếng Anh), đúng hình dạng tự sửa
  /// và phím thô không phải từ tiếng Anh. `restorable`: ⌫ sẽ dựng lại chữ vào bộ đệm.
  func armTypoMissIfBroken(_ pending: PendingCommit, shown: String, restorable: Bool) {
    guard HotPathFlags.current.statisticsEnabled, pending.retroEligible, !shown.isEmpty,
          CommitPolicy.isTypoCorrectionShape(pending.rawKeys, method: typingMethod),
          !AutocorrectDictionary.shared.containsSyllable(shown.nfcDictionaryToken),
          !LexiconManager.shared.isKnownEnglish(pending.rawKeys)
    else { return }
    typoMiss.armKept(rawKeys: pending.rawKeys, shown: shown, restorable: restorable)
  }
}
