//
//  InputProcessor+Commit.swift
//  vkey
//

import Defaults
import Foundation
import VKeyCore

// MARK: - Spell Decision & Macro Commit

/// Phím kết từ: macro, rồi quyết định chính tả (`CommitPolicy`) và thực thi hành động.
extension InputProcessor {
  @discardableResult
  func applySpellDecisionAndAdvance(
    endingChar: Character,
    swallowEndingChar: Bool
  ) -> Bool {
    guard let committed = applySpellDecisionOnCommit(
      endingChar: endingChar,
      swallowEndingChar: swallowEndingChar
    ) else {
      return false
    }
    let keepsContext = endingChar == " "
    newWord(storePrevious: false, keepContext: keepsContext)
    if keepsContext { pushLeftContext(committed) }
    return true
  }

  /// Quyết định + hành động cho từ đang gõ nếu xuống từ lúc này; `nil` khi không xét
  /// (rỗng, tắt kiểm chính tả, màn hình đã là phím thô). Không có hiệu ứng phụ.
  func pendingCommitAction() -> CommitPolicy.Evaluation? {
    guard !wordBuffer.keys.isEmpty, !wordBuffer.transformed.isEmpty else {
      return nil
    }
    guard Defaults[.spellCheckEnabled] else {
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
      autoApplySuggestion: { Defaults[.autoApplyHighConfidenceSuggestion] },
      isEnglishWord: { LexiconManager.shared.isEnglishWord($0) }
    )
  }

  /// Thực thi quyết định ở phím kết từ. `nil` = không đụng màn hình (bên gọi tự xuống từ);
  /// khác `nil` = đã gửi thay thế, giá trị bọc trong là chữ cuối trên màn hình nếu là
  /// tiếng Việt (`nil` bên trong khi trả phím thô).
  private func applySpellDecisionOnCommit(
    endingChar: Character,
    swallowEndingChar: Bool
  ) -> String?? {
    guard let (decision, action, needsRecovery) = pendingCommitAction() else {
      return nil
    }
    let rawInput = String(wordBuffer.keys)
    let current = wordBuffer.transformed

    let typoCorrectionApplied = CommitPolicy.isTypoCorrection(decision: decision, action: action)
    UsageStatistics.shared.recordCommit(
      decision: decision,
      rawInput: rawInput,
      transformed: current,
      appBundleId: activeApp.isEmpty ? nil : activeApp,
      typoCorrectionApplied: typoCorrectionApplied,
      needsRecovery: needsRecovery,
      correctedTo: typoCorrectionApplied ? CommitPolicy.replacedWord(action)?.lowercased() : nil
    )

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
      return .some(nil)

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
          shownBefore: current, rawKeys: rawInput, corrected: word.lowercased(), shownAfter: target))
      }
      return .some(word)
    }
  }

  @discardableResult
  func expandMacroAndAdvance(endingChar: Character) -> Bool {
    guard Defaults[.macroEnabled], !wordBuffer.keepsAsTyped else { return false }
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
