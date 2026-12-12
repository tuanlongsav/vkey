//
//  InputProcessor.swift
//  vkey
//
//  Created by KhanhIceTea on 24/02/2024.
//

import CoreGraphics
import Defaults
import Foundation
import VKeyCore

// MARK: - InputProcessor

/// Bộ điều phối chính của đường gõ phím: nối `WordBuffer`, `AutoCapitalizer`,
/// `MacroExpander`, `SpellDecisionEngine` + `CommitPolicy`, `EmitPlan`
/// (`FocusedFieldClassifier`) và `ReplacementSender`.
class InputProcessor {
  static let NewWordKeys = "`!@#$%^&*()-=[]\\;',./~_+{}|:\"<>?"
  static let NewWordTaskKeys: [TaskKey] = [.Enter, .Space, .Tab]
  static let JumpTaskKeys: [TaskKey] = [.Home, .End, .ArrowUp, .ArrowDown, .ArrowLeft, .ArrowRight]

  public var engine: TypingMethod
  public var typingMethod: TypingMethods
  public var keyLayout = KeyboardUS()
  public var activeApp = ""

  /// v3.9: phân loại field đang focus (push-based từ AppState) — quyết định
  /// diff NFC/NFD (`usesNFCForFocusedField`) và chiến lược gửi (axDirect cho omnibox Chrome).
  public var focusedFieldKind: Focused.FieldKind = .unknown

  let spellDecisionEngine = SpellDecisionEngine.shared

  /// Word buffer manages the current word state.
  var wordBuffer = WordBuffer()

  /// Shift do bàn phím thật báo qua `flagsChanged` (`nil` = chưa theo dõi → tin event).
  public var hardwareShiftDown: Bool?

  /// 2.0 (A5): máy trạng thái tự viết hoa đầu câu.
  private var autoCapitalizer = AutoCapitalizer()

  /// Tối đa 3 từ tiếng Việt vừa xuống bằng Space — ngữ cảnh cho tự sửa — và từ trước không
  /// có thật còn sửa ngược được. Xoá ở mọi `newWord()` không giữ ngữ cảnh (click, phím di
  /// chuyển, phím tắt, dấu câu, Secure Input bật — `EventHook`) và khi ⌫ lùi qua ranh giới từ.
  /// Ghi ở `InputProcessor+Commit` (đẩy từ, sửa ngược) và `newWord` / ⌫.
  var leftContext = LeftContext()

  /// ⌫ ngay sau tự sửa: lần thay đang chờ + cờ không sửa lại từ vừa hoàn tác + lần hoàn tác
  /// chờ chốt (chỉ ghi nhận "từ chối" khi chữ thô khôi phục xuống nguyên vẹn).
  private(set) var typoUndo = TypoUndoTracker()

  /// Người gõ tự sửa chữ vkey bỏ sót / sửa sai (⌫ rồi gõ lại) — cho sổ lỗi gõ
  /// (`InputProcessor+TypoBook`). Chỉ chạy khi bật thống kê.
  var typoMiss = TypoMissTracker()

  // MARK: - Từ lạ: HUD gợi ý (chế độ `notifyOnly`)

  /// Gọi trên LUỒNG EVENT TAP khi giữ một từ lạ ở chế độ "Chỉ báo": `(chữ, gợi ý ≤ 3)`.
  /// Bên gắn (`AppState`) phải tự đẩy sang main và không được chặn.
  var onUnknownSyllableNotice: ((_ word: String, _ suggestions: [String]) -> Void)?
  /// Giãn nhịp giữa hai lần báo (giây).
  var unknownSyllableNoticeInterval: TimeInterval = 2
  /// Đồng hồ cho giãn nhịp (test thay được).
  var noticeClock: () -> Date = Date.init
  private var lastUnknownSyllableNoticeAt: Date?

  // MARK: - Convenience accessors (preserve existing API for tests)

  public var keys: [Character] { get { wordBuffer.keys } set { wordBuffer.keys = newValue } }
  public var stopProcessing: Bool { get { wordBuffer.stopProcessing } set { wordBuffer.stopProcessing = newValue } }
  public var lastTransformed: String { get { wordBuffer.lastTransformed } set { wordBuffer.lastTransformed = newValue } }
  public var transformed: String { get { wordBuffer.transformed } set { wordBuffer.transformed = newValue } }
  public var previousWordState: TiengVietState? { get { wordBuffer.previousWordState } set { wordBuffer.previousWordState = newValue } }
  public var wordState: TiengVietState { get { wordBuffer.wordState } set { wordBuffer.wordState = newValue } }

  // MARK: - Init & Configuration

  init(method: TypingMethods) {
    typingMethod = method
    engine = typingMethod.makeEngine()
    // Khởi tạo sớm ngoài đường gõ phím (init đã tự reload).
    _ = LexiconManager.shared
  }

  public func changeTypingMethod(newMethod: TypingMethods) {
    typingMethod = newMethod
    engine = typingMethod.makeEngine()
    newWord()
  }

  /// ⚠️ CỐ Ý KHÔNG GỌI `newWord()` Ở ĐÂY — xem ghi chú hồi quy Spotlight (v4.23):
  /// `activeApp` có thể dao động giữa overlay và app nền trên macOS 26.
  public func changeActiveApp(_ app: String) {
    let appChanged = app != activeApp
    activeApp = app
    if appChanged {
      resetSentenceCapitalizeState()
      UsageStatistics.shared.breakPhraseContext()
    }
  }

  /// Huỷ trạng thái chờ viết hoa đầu câu khi con trỏ di chuyển / ngữ cảnh bị gián đoạn.
  public func resetSentenceCapitalizeState() {
    autoCapitalizer.reset()
  }

  // MARK: - Word & EmitPlan Operations

  public func newWord(storePrevious: Bool = false, keepContext: Bool = false) {
    if !keepContext {
      leftContext.removeAll()
      typoUndo.cancel()
      typoMiss.cancel()
      UsageStatistics.shared.breakPhraseContext()
    }
    // Từ mới bắt đầu mà chưa chốt chữ thô vừa hoàn tác (click, phím tắt, đổi field…): bỏ,
    // không ghi. Phím kết thúc từ đã được xét ở đầu `handleEvent`, trước `newWord` của nó.
    typoUndo.dropRejection()
    typoUndo.suppressed = false
    wordBuffer.newWord(storePrevious: storePrevious)
  }

  /// 6.0: chạm-thả phím bổ trợ "giữ nguyên từ" (EventHook gọi trên luồng event tap).
  /// Chỉ có tác dụng giữa từ: từ rỗng thì bỏ qua.
  public func keepCurrentWordAsTyped() {
    guard !wordBuffer.keys.isEmpty else { return }
    wordBuffer.keepsAsTyped = true
  }

  /// Kế hoạch phát cho MỘT lần gửi. Đo lại mỗi lần gọi, trừ khi `nfdEmitPlan`
  /// đã kích hoạt (F1 — chốt NFD sau lần gửi đầu có `backspaceCount > 0`).
  func emitPlan() -> EmitPlan {
    if let locked = wordBuffer.nfdEmitPlan {
      return locked
    }
    return FocusedFieldClassifier.emitPlan(fieldKind: focusedFieldKind, bundleId: activeApp)
  }

  func usesNFCForFocusedField() -> Bool {
    FocusedFieldClassifier.usesNFC(fieldKind: focusedFieldKind, bundleId: activeApp)
  }

  func focusedFieldIsBrowserChrome() -> Bool {
    FocusedFieldClassifier.isBrowserChrome(fieldKind: focusedFieldKind, bundleId: activeApp)
  }

  /// Kích hoạt chốt NFD (F1) sau lần gửi có backspace thật sự trên nhánh NFD `.webContent`.
  private func noteConsequentialNfdEmit(_ plan: EmitPlan, backspaceCount: Int) {
    guard backspaceCount > 0, !plan.usesNFC, wordBuffer.nfdEmitPlan == nil else { return }
    guard focusedFieldKind == .webContent else { return }
    wordBuffer.nfdEmitPlan = plan
  }

  /// Ghi nhận lần gửi đã xảy ra — chỉ cho test (`@testable import`).
  internal func recordConsequentialEmitForTests(_ replacement: EmitPlan.Replacement) {
    noteConsequentialNfdEmit(replacement.plan, backspaceCount: replacement.backspaceCount)
  }

  /// Dạng THÔ của `pop`, nhận trục rời (giữ cho test đối chiếu hai trục).
  /// Đường gõ thật phải dùng `pop(plan:)`.
  public func pop(usesNFC: Bool) -> (Int, [Character]) {
    wordBuffer.pop(engine: engine, usesNFC: usesNFC, env: .current)
  }

  /// Pop THEO KẾ HOẠCH (`EmitPlan.pop`): trục replay/đếm là chính trục sẽ phát ra.
  func pop(plan: EmitPlan) -> EmitPlan.Replacement {
    plan.pop(&wordBuffer, engine: engine, env: .current)
  }

  public func push(char: Character) {
    wordBuffer.push(char: char, engine: engine, env: .current)
  }

  // MARK: - Main Input Handler

  public func handleEvent(event: CGEvent) -> Unmanaged<CGEvent>? {
    let flags = event.flags
    let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
    // Lần ⌫ hoàn tác trước đó chờ chốt: phím này kết thúc từ mà phím thô còn nguyên → người
    // gõ giữ chữ thô, ghi nhận từ chối; phím khác → bỏ, không ghi. Xét trước khi xử lý phím.
    if typoUndo.pendingRejection != nil,
       let rejected = typoUndo.resolveRejection(
         endsWord: isWordEndingKey(keyCode: keyCode, flags: flags), keys: String(wordBuffer.keys))
    {
      recordUndoRejection(rejected)
    }
    // Trạng thái chờ hoàn tác chỉ sống đúng một phím.
    let undo = typoUndo.take()
    if let undo, wordBuffer.keys.isEmpty,
       !flags.contains(.maskCommand), !flags.contains(.maskControl), !flags.contains(.maskAlternate),
       keyLayout.mapTask(keyCode: keyCode) == .Delete
    {
      performAutoCorrectUndo(undo)
      return nil
    }
    let eventShift = flags.contains(.maskShift)
    let isShift = hardwareShiftDown.map { eventShift && $0 } ?? eventShift
    let isCapsLock = keyLayout.isLetterKey(keyCode: keyCode) && flags.contains(.maskAlphaShift)
    let shifted = isShift != isCapsLock

    if flags.contains(.maskCommand) || flags.contains(.maskControl)
      || flags.contains(.maskAlternate)
    {
      newWord()
      resetSentenceCapitalizeState()
      return Unmanaged.passUnretained(event)
    }

    if let taskKey = keyLayout.mapTask(keyCode: keyCode) {
      return handleTaskKey(taskKey, event: event)
    } else if let newChar = keyLayout.mapText(keyCode: keyCode, withShift: shifted) {
      return handleTextChar(newChar, event: event)
    }

    return passThrough(event)
  }

  /// Phím chốt từ đang gõ như `handleTaskKey` / `handleTextChar`: Space, Enter, Tab hoặc dấu
  /// câu (`NewWordKeys`), không kèm ⌘ / ⌃ / ⌥.
  private func isWordEndingKey(keyCode: Int64, flags: CGEventFlags) -> Bool {
    if flags.contains(.maskCommand) || flags.contains(.maskControl) || flags.contains(.maskAlternate) {
      return false
    }
    if let taskKey = keyLayout.mapTask(keyCode: keyCode) {
      return InputProcessor.NewWordTaskKeys.contains(taskKey)
    }
    let eventShift = flags.contains(.maskShift)
    let isShift = hardwareShiftDown.map { eventShift && $0 } ?? eventShift
    guard let char = keyLayout.mapText(keyCode: keyCode, withShift: isShift) else { return false }
    return InputProcessor.NewWordKeys.contains(char)
  }

  /// Trả event về app; gỡ `maskShift` kẹt trên phím chữ và Backspace khi phần cứng không giữ Shift.
  private func passThrough(_ event: CGEvent) -> Unmanaged<CGEvent> {
    let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
    let inScope =
      keyLayout.isLetterKey(keyCode: keyCode)
      || keyCode == Int64(EventSimulator.KeyCode.delete)
    if inScope,
       hardwareShiftDown == false,
       event.flags.contains(.maskShift),
       !event.flags.contains(.maskCommand),
       !event.flags.contains(.maskControl),
       !event.flags.contains(.maskAlternate)
    {
      event.flags.remove(.maskShift)
    }
    return Unmanaged.passUnretained(event)
  }

  // MARK: - Private Event Handlers

  private func handleTaskKey(_ taskKey: TaskKey, event: CGEvent) -> Unmanaged<CGEvent>? {
    if InputProcessor.NewWordTaskKeys.contains(taskKey) {
      autoCapitalizer.handleTaskKey(taskKey)

      if taskKey == .Space, expandMacroAndAdvance(endingChar: " ") {
        return nil
      }

      if taskKey == .Space {
        if commitWordOnSpace() { return nil }
      } else {
        if taskKey == .Enter {
          recordWordBeforeEnterIfEligible()
        }
        resolveTypoMiss(rawKeys: String(wordBuffer.keys), final: wordBuffer.transformed)
        newWord()
      }
    } else if taskKey == .Escape {
      resetSentenceCapitalizeState()
      let orig = String(wordBuffer.keys)
      let currentTransformed = wordBuffer.transformed
      if !wordBuffer.wordState.isBlank && currentTransformed != orig {
        sendTypedReplacement(emitPlan().replacement(from: currentTransformed, to: orig))
        newWord()
        return nil
      }
      newWord()
    } else if taskKey == .Delete {
      // Lùi qua ranh giới từ → từ trước thành từ đang sửa: ngữ cảnh không còn đúng.
      if wordBuffer.keys.isEmpty {
        leftContext.removeAll()
        UsageStatistics.shared.breakPhraseContext()
      }
      let plan = emitPlan()
      if ReplacementSender.sendsViaAXDirect(plan, activeApp: activeApp), Focused.focusedTextHasSelection() {
        typoMiss.cancel()
        return passThrough(event)
      }
      let keysBefore = wordBuffer.keys.count
      let replacement = pop(plan: plan)
      if typoMiss.isArmed {
        typoMiss.backspace(keysBefore: keysBefore, keysAfter: wordBuffer.keys.count)
      }
      if !replacement.isEmpty {
        sendTypedReplacement(replacement)
        return nil
      }
    } else if InputProcessor.JumpTaskKeys.contains(taskKey) {
      newWord()
      resetSentenceCapitalizeState()
    }
    return passThrough(event)
  }

  private func handleTextChar(_ incomingChar: Character, event: CGEvent) -> Unmanaged<CGEvent>? {
    if InputProcessor.NewWordKeys.firstIndex(of: incomingChar) != nil {
      autoCapitalizer.handlePunctuation(incomingChar)

      if expandMacroAndAdvance(endingChar: incomingChar) {
        return nil
      }
      if applySpellDecisionAndAdvance(endingChar: incomingChar, swallowEndingChar: true) {
        return nil
      }
      newWord(storePrevious: true)
      return passThrough(event)
    }

    let (newChar, didAutoCapitalize) = autoCapitalizer.transformIncomingChar(
      incomingChar,
      enabled: HotPathFlags.current.autoCapitalizeEnabled
    )
    if wordBuffer.keys.isEmpty {
      wordBuffer.firstLetterAutoCapitalized = didAutoCapitalize
    }
    if typoMiss.isArmed { typoMiss.letter(keysBefore: wordBuffer.keys.count) }

    push(char: newChar)

    if didAutoCapitalize {
      let plan = emitPlan()
      var replacement = plan.replacement(from: lastTransformed, to: transformed)
      if replacement.isEmpty {
        replacement = plan.insertion(of: [newChar])
      }
      sendTypedReplacement(replacement)
      return nil
    }

    let replacement = emitPlan().replacement(from: lastTransformed, to: transformed)

    if let firstDiffChar = replacement.diffChars.first,
      replacement.diffChars.count == 1 && firstDiffChar == newChar
        && replacement.backspaceCount == 0
    {
      return passThrough(event)
    }

    sendTypedReplacement(replacement)
    return nil
  }

  /// Mọi lần thay chữ của đường gõ: ghi chốt NFD (F1) rồi phát qua `ReplacementSender`.
  func sendTypedReplacement(_ replacement: EmitPlan.Replacement) {
    noteConsequentialNfdEmit(replacement.plan, backspaceCount: replacement.backspaceCount)
    ReplacementSender.send(replacement, activeApp: activeApp)
  }

  /// Ghi lần tự sửa vừa gửi ở phím Space — ⌫ ngay phím kế tiếp sẽ hoàn tác.
  func armTypoUndo(_ undo: TypoUndoTracker.Undo) {
    typoUndo.arm(undo)
  }

  /// ⌫ ngay sau khi tự sửa: thay chữ đã sửa (kèm dấu cách) bằng đúng chữ cũ — sửa ngược thì
  /// trả cả hai từ như trên màn hình trước lần sửa đó (từ trước đã được tự sửa ở Space trước
  /// thì giữ bản đã sửa ấy: ⌫ chỉ lùi một bước) —, dựng lại từ đang gõ từ phím thô và không tự
  /// sửa lại từ đó. Việc ghi nhận từ chối (`recordUndoRejection`) hoãn tới khi chữ thô này
  /// được chốt nguyên vẹn: ⌫ tiếp để xoá cả chữ gõ lại thì không ghi gì.
  private func performAutoCorrectUndo(_ undo: TypoUndoTracker.Undo) {
    sendTypedReplacement(emitPlan().replacement(from: undo.shownAfter, to: undo.shownBefore))
    newWord()
    for c in undo.rawKeys { push(char: c) }
    typoUndo.suppressed = true
    typoUndo.holdRejection(undo, restoredKeys: String(wordBuffer.keys))
    // Sửa tiếp rồi xuống thành chữ khác chữ đã sửa → ghi lần sửa sai (sổ lỗi gõ).
    if undo.currentCorrected, HotPathFlags.current.statisticsEnabled {
      typoMiss.armUndone(rawKeys: undo.rawKeys, corrected: undo.corrected)
    }
  }

  /// Người gõ giữ chữ thô vừa hoàn tác (chốt nguyên vẹn): ghi chuỗi phím của từ đã bị sửa
  /// (hoàn tác lần thứ hai thì lần sau khỏi sửa), trừ từ trước vkey đã tự sửa (⌫ chỉ từ chối
  /// bước sửa ngược); bớt nhật ký tự sửa và phản hồi âm cho mô hình thói quen.
  private func recordUndoRejection(_ undo: TypoUndoTracker.Undo) {
    if let previous = undo.previous {
      if !previous.autoCorrected { TypoCorrectionExceptions.recordUndo(previous.rawKeys) }
      // Sửa ngược 2 từ: giảm nhẹ cụm `(previous.corrected, currentFinal)` vừa bị từ chối.
      UsageStatistics.shared.recordTypoUndo(
        raw: previous.rawKeys,
        corrected: previous.corrected,
        rejectedPhrase: [previous.corrected, undo.corrected]
      )
    }
    if undo.currentCorrected {
      TypoCorrectionExceptions.recordUndo(undo.rawKeys)
      // Nếu vừa sửa ngược 2 từ thì khối `undo.previous` phía trên đã giảm cụm 2 từ rồi;
      // chỉ truyền `rejectedPhrase` ở nhánh 1 từ để tránh giảm hai lần (×0.49).
      let rejected = undo.previous == nil ? undo.leftWord.map { [$0, undo.corrected] } : nil
      let origWord = undo.currentShownBefore ?? (undo.previous == nil ? undo.shownBefore : nil)
      let intended: [String]? = if let left = undo.leftWord,
                                   let orig = origWord,
                                   !orig.isEmpty, !orig.contains(" ") {
        [left, orig]
      } else {
        nil
      }
      UsageStatistics.shared.recordTypoUndo(
        raw: undo.rawKeys,
        corrected: undo.corrected,
        rejectedPhrase: rejected,
        intendedPhrase: intended
      )
    }
  }

  /// Báo HUD từ lạ, giãn nhịp `unknownSyllableNoticeInterval`. Chỉ gọi callback (bên gắn
  /// tự đẩy sang main) — không chặn luồng event tap.
  func postUnknownSyllableNotice(word: String, suggestions: [String]) {
    guard let onUnknownSyllableNotice else { return }
    let now = noticeClock()
    if let last = lastUnknownSyllableNoticeAt,
       now.timeIntervalSince(last) < unknownSyllableNoticeInterval
    {
      return
    }
    lastUnknownSyllableNoticeAt = now
    onUnknownSyllableNotice(word, suggestions)
  }
}
