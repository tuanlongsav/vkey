//
//  InputProcessor+Commit.swift
//  vkey
//

import Defaults
import Foundation
import VKeyCore

// MARK: - Spell Decision & Macro Commit

/// Phím kết từ: macro, rồi quyết định chính tả (`CommitPolicy`) và thực thi hành động;
/// ở phím Space thêm sửa ngược từ trước theo cụm.
extension InputProcessor {
  /// Từ đang gõ chụp lại ở phím kết từ, trước khi `newWord()` xoá bộ đệm.
  struct PendingCommit {
    let evaluation: CommitPolicy.Evaluation?
    let rawKeys: String
    /// Chữ trên màn hình (chưa gồm ký tự kết từ).
    let shown: String
    let firstLetterAutoCapitalized: Bool
    /// Người gõ đã chạm phím "giữ nguyên từ" cho từ này.
    let keepsAsTyped: Bool
    /// Ngữ cảnh trái ngay trước từ này có phải tiếng Việt không (phân loại từ không dấu).
    let hadVietnameseLeftContext: Bool
    /// Từ này được xét chính tả (bật kiểm chính tả, không "giữ nguyên từ", không vừa ⌫ hoàn
    /// tác) và không bị coi là tiếng Anh — điều kiện để nó thành ứng viên sửa ngược.
    let retroEligible: Bool
  }

  /// Chữ cuối sau khi thực thi quyết định ở phím kết từ.
  struct CommitOutcome {
    /// Chữ tiếng Việt cuối cùng; `nil` khi đã trả phím thô.
    let word: String?
    /// Chữ trên màn hình (không gồm ký tự kết từ).
    let shown: String
    /// `shown` là chữ vkey vừa tự sửa (còn được sửa ngược theo từ sau).
    var autoCorrected = false
  }

  func snapshotPendingCommit() -> PendingCommit {
    let evaluation = pendingCommitAction()
    // Trả phím thô tiếng Anh thì không sửa ngược. `.keepRaw` (phím huỷ dấu thừa `ddder`, phím
    // dấu đúp mà tự sửa bỏ dở) vẫn được: `CommitPolicy.retroCorrection` tự loại từ tiếng Anh.
    var englishDecision = false
    if case .restoreRawEnglish = evaluation?.decision { englishDecision = true }
    return PendingCommit(
      evaluation: evaluation,
      rawKeys: String(wordBuffer.keys),
      shown: wordBuffer.transformed,
      firstLetterAutoCapitalized: wordBuffer.firstLetterAutoCapitalized,
      keepsAsTyped: wordBuffer.keepsAsTyped,
      hadVietnameseLeftContext: !leftContext.words.isEmpty,
      retroEligible: !wordBuffer.keys.isEmpty && HotPathFlags.current.spellCheckEnabled
        && !wordBuffer.keepsAsTyped && !typoUndo.suppressed && !englishDecision
    )
  }

  @discardableResult
  func applySpellDecisionAndAdvance(
    endingChar: Character,
    swallowEndingChar: Bool
  ) -> Bool {
    advance(snapshotPendingCommit(), endingChar: endingChar, swallowEndingChar: swallowEndingChar)
  }

  /// Phím Space (sau macro): sửa ngược / quyết định chính tả rồi xuống từ, giữ ngữ cảnh.
  /// `true` = đã gửi thay thế (nuốt Space); `false` = Space đi tiếp tới app.
  func commitWordOnSpace() -> Bool {
    let pending = snapshotPendingCommit()
    if advance(pending, endingChar: " ", swallowEndingChar: true) {
      return true
    }
    // Không đụng màn hình: chữ trên màn hình chính là chữ xuống từ.
    newWord(storePrevious: true, keepContext: true)
    pushLeftContext(CommitOutcome(word: pending.shown, shown: pending.shown), from: pending)
    // ⌫ ngay sau Space sẽ dựng lại chữ này vào bộ đệm.
    armTypoMissIfBroken(pending, shown: pending.shown, restorable: true)
    return false
  }

  /// Thực thi ở phím kết từ; `false` = chưa đụng màn hình, chưa xuống từ.
  private func advance(
    _ pending: PendingCommit,
    endingChar: Character,
    swallowEndingChar: Bool
  ) -> Bool {
    if endingChar == " ", swallowEndingChar, applyRetroCorrectionAndAdvance(pending) {
      return true
    }
    let keepsContext = endingChar == " "
    guard let outcome = applySpellDecisionOnCommit(
      pending,
      endingChar: endingChar,
      swallowEndingChar: swallowEndingChar
    ) else {
      if pending.evaluation == nil {
        recordUnmarkedCommit(pending, keepsPhraseContext: keepsContext)
      }
      resolveTypoMiss(rawKeys: pending.rawKeys, final: pending.shown)
      return false
    }
    resolveTypoMiss(rawKeys: pending.rawKeys, final: outcome.shown)
    newWord(storePrevious: false, keepContext: keepsContext)
    if keepsContext { pushLeftContext(outcome, from: pending) }
    // Màn hình đã được thay bằng phím thô (bộ đệm không giữ chữ): ⌫ chỉ xoá từng ký tự.
    if endingChar == " ", outcome.word == nil {
      armTypoMissIfBroken(pending, shown: outcome.shown, restorable: false)
    }
    return true
  }

  /// Quyết định + hành động cho từ đang gõ nếu xuống từ lúc này; `nil` khi không xét
  /// (rỗng, tắt kiểm chính tả, màn hình đã là phím thô). Không có hiệu ứng phụ.
  func pendingCommitAction() -> CommitPolicy.Evaluation? {
    guard !wordBuffer.keys.isEmpty, !wordBuffer.transformed.isEmpty else {
      return nil
    }
    guard HotPathFlags.current.spellCheckEnabled else {
      return nil
    }
    return CommitPolicy.evaluate(
      word: wordBuffer,
      method: typingMethod,
      env: .current,
      leftContext: leftContext.words,
      typoSuppressed: typoUndo.suppressed,
      engine: spellDecisionEngine,
      config: .currentFromDefaults,
      exceptions: TypoCorrectionExceptions.current,
      lookup: { .current },
      autoApplySuggestion: { HotPathFlags.current.autoApplyHighConfidenceSuggestion },
      isEnglishWord: { LexiconManager.shared.isKnownEnglish($0) }
    )
  }

  /// Ghi thống kê cho quyết định ở phím kết từ.
  private func recordCommit(
    _ evaluation: CommitPolicy.Evaluation,
    _ pending: PendingCommit,
    keepsPhraseContext: Bool
  ) {
    let (decision, action, needsRecovery) = evaluation
    let typoCorrectionApplied = CommitPolicy.isTypoCorrection(decision: decision, action: action)
    UsageStatistics.shared.recordCommit(
      decision: decision,
      rawInput: pending.rawKeys,
      transformed: pending.shown,
      appBundleId: activeApp.isEmpty ? nil : activeApp,
      typoCorrectionApplied: typoCorrectionApplied,
      needsRecovery: needsRecovery,
      correctedTo: typoCorrectionApplied ? CommitPolicy.replacedWord(action)?.lowercased() : nil,
      keepsPhraseContext: keepsPhraseContext
    )
  }

  /// Ghi thống kê cho từ không qua nhánh đánh giá (đặc biệt từ không dấu `current == rawInput`:
  /// `anh`, `em`, `cho`, `sinh`, `ty`, `hello`, `swift`…) để không bị đứt chuỗi cụm và đẻ cụm ma.
  private func recordUnmarkedCommit(_ pending: PendingCommit, keepsPhraseContext: Bool) {
    guard HotPathFlags.current.statisticsEnabled else { return }
    guard !pending.rawKeys.isEmpty, !pending.shown.isEmpty, !pending.keepsAsTyped else {
      UsageStatistics.shared.breakPhraseContext()
      return
    }
    let app = activeApp.isEmpty ? nil : activeApp
    if pending.shown == pending.rawKeys {
      UsageStatistics.shared.recordUnmarkedCommit(
        word: pending.shown,
        appBundleId: app,
        hasVietnameseLeftContext: pending.hadVietnameseLeftContext,
        keepsPhraseContext: keepsPhraseContext
      )
    } else if !HotPathFlags.current.spellCheckEnabled,
              LexiconManager.shared.isMeaningfulVietnameseSyllable(pending.shown) {
      UsageStatistics.shared.recordCommit(
        decision: .keepVietnamese,
        rawInput: pending.rawKeys,
        transformed: pending.shown,
        appBundleId: app,
        keepsPhraseContext: keepsPhraseContext
      )
    } else {
      UsageStatistics.shared.breakPhraseContext()
    }
  }

  /// Ghi nhẹ từ cuối dòng trước phím Enter (chỉ thống kê từ sạch có nghĩa, không đụng màn hình).
  func recordWordBeforeEnterIfEligible() {
    guard HotPathFlags.current.statisticsEnabled,
          !wordBuffer.keys.isEmpty,
          !wordBuffer.transformed.isEmpty,
          !wordBuffer.keepsAsTyped
    else { return }
    let options = EngineOptions.currentFromDefaults
    let needsRecovery = wordBuffer.wordState.needsRecovery(options: options)
      || (wordBuffer.stopProcessing && !wordBuffer.stoppedByEnglishWord)
    guard !needsRecovery else { return }
    let rawKeys = String(wordBuffer.keys)
    let shown = wordBuffer.transformed
    let app = activeApp.isEmpty ? nil : activeApp
    if shown == rawKeys {
      UsageStatistics.shared.recordUnmarkedCommit(
        word: shown,
        appBundleId: app,
        hasVietnameseLeftContext: !leftContext.words.isEmpty,
        keepsPhraseContext: false
      )
    } else if LexiconManager.shared.isMeaningfulVietnameseSyllable(shown) {
      UsageStatistics.shared.recordCommit(
        decision: .keepVietnamese,
        rawInput: rawKeys,
        transformed: shown,
        appBundleId: app,
        keepsPhraseContext: false
      )
    }
  }

  /// Thực thi quyết định ở phím kết từ. `nil` = không đụng màn hình (bên gọi tự xuống từ);
  /// khác `nil` = đã gửi thay thế.
  private func applySpellDecisionOnCommit(
    _ pending: PendingCommit,
    endingChar: Character,
    swallowEndingChar: Bool
  ) -> CommitOutcome? {
    guard let evaluation = pending.evaluation else {
      return nil
    }
    let (decision, action, _) = evaluation
    let rawInput = pending.rawKeys
    let current = pending.shown
    let typoCorrectionApplied = CommitPolicy.isTypoCorrection(decision: decision, action: action)
    recordCommit(evaluation, pending, keepsPhraseContext: endingChar == " ")

    switch action {
    case .none:
      return nil

    case .notify(let word, let suggestions):
      postUnknownSyllableNotice(word: word, suggestions: suggestions)
      return nil

    case .restoreRaw(let restoredWord):
      let target = MacroExpander.commitReplacementTarget(
        word: restoredWord,
        endingChar: endingChar,
        includeEndingChar: swallowEndingChar
      )
      let plan = emitPlan()
      if ReplacementSender.sendsViaAXDirect(plan, activeApp: activeApp) {
        sendTypedReplacement(plan.replacement(from: current, to: target))
      } else {
        ReplacementSender.retypeWholeWord(target, plan: plan)
      }
      return CommitOutcome(word: nil, shown: restoredWord)

    case .replace(let word):
      let target = MacroExpander.commitReplacementTarget(
        word: word,
        endingChar: endingChar,
        includeEndingChar: swallowEndingChar
      )
      sendTypedReplacement(emitPlan().replacement(from: current, to: target))
      if typoCorrectionApplied, endingChar == " ", swallowEndingChar {
        // `newWord(keepContext: true)` của đường Space giữ trạng thái này tới phím kế tiếp.
        armTypoUndo(.init(
          shownBefore: current, rawKeys: rawInput, corrected: word.lowercased(), shownAfter: target,
          leftWord: leftContext.words.last))
      }
      return CommitOutcome(word: word, shown: word, autoCorrected: typoCorrectionApplied)
    }
  }

  /// Phím Space: nếu từ trước (`leftContext.previous`) không có thật và từ đang xuống ghép
  /// cụm chắc chắn với một cách sửa của nó, thay cả "trước␣nay" trên màn hình bằng MỘT lần
  /// gửi (gồm cả quyết định của từ đang xuống), ghi ⌫ hoàn tác cho cả cặp rồi xuống từ.
  /// `false` = không sửa ngược, chưa đụng gì.
  private func applyRetroCorrectionAndAdvance(_ pending: PendingCommit) -> Bool {
    guard let previous = leftContext.previous,
          previous.appBundleId == activeApp,
          !pending.rawKeys.isEmpty, pending.retroEligible,
          HotPathFlags.current.phraseRetroCorrection
    else { return false }
    // Chữ cuối của từ đang xuống: từ trả phím thô / tiếng Anh thì không sửa ngược.
    let currentFinal: String
    var currentCorrected = false
    switch pending.evaluation?.action {
    case nil, .some(.none), .some(.notify):
      currentFinal = pending.shown
    case .some(.replace(let word)):
      currentFinal = word
      currentCorrected = pending.evaluation.map {
        CommitPolicy.isTypoCorrection(decision: $0.decision, action: $0.action)
      } ?? false
    case .some(.restoreRaw):
      return false
    }
    let plan = emitPlan()
    guard ReplacementSender.allowsMultiWordRewrite(plan, activeApp: activeApp),
          let corrected = CommitPolicy.retroCorrection(
            previous: previous,
            current: currentFinal,
            method: typingMethod,
            env: .current,
            config: .currentFromDefaults,
            exceptions: TypoCorrectionExceptions.current,
            lookup: { .current },
            isEnglishWord: { LexiconManager.shared.isKnownEnglish($0) })
    else { return false }

    if let evaluation = pending.evaluation {
      recordCommit(evaluation, pending, keepsPhraseContext: true)
      if case .notify(let word, let suggestions) = evaluation.action {
        postUnknownSyllableNotice(word: word, suggestions: suggestions)
      }
    } else {
      recordUnmarkedCommit(pending, keepsPhraseContext: true)
    }
    UsageStatistics.shared.recordRetroCorrection(raw: previous.rawKeys, corrected: corrected.lowercased())
    resolveTypoMiss(rawKeys: pending.rawKeys, final: currentFinal)
    let shownBefore = previous.shown + " " + pending.shown
    let target = corrected + " " + currentFinal + " "
    sendTypedReplacement(plan.replacement(from: shownBefore, to: target))
    armTypoUndo(.init(
      shownBefore: shownBefore, rawKeys: pending.rawKeys,
      corrected: currentFinal.lowercased(), shownAfter: target,
      currentCorrected: currentCorrected,
      previous: .init(
        rawKeys: previous.rawKeys, corrected: corrected.lowercased(),
        autoCorrected: previous.autoCorrected),
      leftWord: corrected.lowercased(),
      currentShownBefore: pending.shown))
    leftContext.replacePrevious(with: corrected)
    newWord(storePrevious: false, keepContext: true)
    pushLeftContext(CommitOutcome(word: currentFinal, shown: currentFinal), from: nil)
    return true
  }

  /// Đẩy từ vừa xuống bằng Space vào ngữ cảnh trái; từ không có thật hoặc vừa được tự sửa
  /// (và được xét chính tả) thì giữ làm ứng viên sửa ngược cho từ kế tiếp.
  func pushLeftContext(_ outcome: CommitOutcome, from pending: PendingCommit?) {
    let broken = pending.flatMap { pending -> LeftContext.PreviousWord? in
      guard pending.retroEligible, !outcome.shown.isEmpty else { return nil }
      return LeftContext.PreviousWord(
        rawKeys: pending.rawKeys, shown: outcome.shown,
        firstLetterAutoCapitalized: pending.firstLetterAutoCapitalized, appBundleId: activeApp,
        autoCorrected: outcome.autoCorrected)
    }
    leftContext.push(outcome.word, brokenWord: broken) {
      AutocorrectDictionary.shared.containsSyllable($0)
    }
  }

  @discardableResult
  func expandMacroAndAdvance(endingChar: Character) -> Bool {
    guard HotPathFlags.current.macroEnabled, !wordBuffer.keepsAsTyped else { return false }
    let current = wordBuffer.transformed
    guard
      let target = MacroExpander.macroTarget(
        for: current,
        rawKeys: String(wordBuffer.keys),
        endingChar: endingChar,
        macros: MacroExpander.cachedMacros
      )
    else {
      return false
    }
    sendTypedReplacement(emitPlan().replacement(from: current, to: target))
    newWord(storePrevious: false)
    return true
  }
}
