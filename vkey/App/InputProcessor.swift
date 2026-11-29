//
//  InputProcessor.swift
//  vkey
//
//  Created by KhanhIceTea on 24/02/2024.
//

import CoreGraphics
import Defaults
import Foundation

// MARK: - InputProcessor

/// Bộ điều phối chính của đường gõ phím: nối `WordBuffer`, `AutoCapitalizer`,
/// `MacroExpander`, `SpellDecisionEngine`, `EmitPlan`, `AppCompatibilityRegistry`
/// và `EventSimulator`.
class InputProcessor {
  static let NewWordKeys = "`!@#$%^&*()-=[]\\;',./~_+{}|:\"<>?"
  static let NewWordTaskKeys: [TaskKey] = [.Enter, .Space, .Tab]
  static let JumpTaskKeys: [TaskKey] = [.Home, .End, .ArrowUp, .ArrowDown, .ArrowLeft, .ArrowRight]

  public var engine: TypingMethod
  public var typingMethod: TypingMethods
  public var keyLayout = KeyboardUS()
  public var activeApp = ""

  /// v3.9: phân loại field đang focus (push-based từ AppState) — quyết định
  /// diff NFC/NFD (`usesNFCForFocusedField`) và chiến lược gửi
  /// (`effectiveTypingStrategy` → axDirect cho omnibox Chrome).
  public var focusedFieldKind: Focused.FieldKind = .unknown

  private let spellDecisionEngine = SpellDecisionEngine.shared

  /// Word buffer manages the current word state.
  var wordBuffer = WordBuffer()

  /// Shift do bàn phím thật báo qua `flagsChanged` (`nil` = chưa theo dõi → tin event).
  public var hardwareShiftDown: Bool?

  /// 2.0 (A5): máy trạng thái tự viết hoa đầu câu.
  private var autoCapitalizer = AutoCapitalizer()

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

  public var keys: [Character] {
    get { wordBuffer.keys }
    set { wordBuffer.keys = newValue }
  }

  public var stopProcessing: Bool {
    get { wordBuffer.stopProcessing }
    set { wordBuffer.stopProcessing = newValue }
  }

  public var lastTransformed: String {
    get { wordBuffer.lastTransformed }
    set { wordBuffer.lastTransformed = newValue }
  }

  public var transformed: String {
    get { wordBuffer.transformed }
    set { wordBuffer.transformed = newValue }
  }

  public var previousWordState: TiengVietState? {
    get { wordBuffer.previousWordState }
    set { wordBuffer.previousWordState = newValue }
  }

  public var wordState: TiengVietState {
    get { wordBuffer.wordState }
    set { wordBuffer.wordState = newValue }
  }

  // MARK: - Init & Configuration

  init(method: TypingMethods) {
    typingMethod = method
    engine = typingMethod == .Telex ? Telex() : VNI()
    // Khởi tạo sớm ngoài đường gõ phím (init đã tự reload).
    _ = LexiconManager.shared
  }

  public func changeTypingMethod(newMethod: TypingMethods) {
    typingMethod = newMethod
    engine = typingMethod == .Telex ? Telex() : VNI()
    newWord()
  }

  /// ⚠️ CỐ Ý KHÔNG GỌI `newWord()` Ở ĐÂY — xem ghi chú hồi quy Spotlight (v4.23):
  /// `activeApp` có thể dao động giữa overlay và app nền trên macOS 26.
  public func changeActiveApp(_ app: String) {
    let appChanged = app != activeApp
    activeApp = app
    if appChanged {
      resetSentenceCapitalizeState()
    }
  }

  /// Huỷ trạng thái chờ viết hoa đầu câu khi con trỏ di chuyển / ngữ cảnh bị gián đoạn.
  public func resetSentenceCapitalizeState() {
    autoCapitalizer.reset()
  }

  // MARK: - Word & EmitPlan Operations

  public func newWord(storePrevious: Bool = false) {
    wordBuffer.newWord(storePrevious: storePrevious)
  }

  /// Kế hoạch phát cho MỘT lần gửi. Đo lại mỗi lần gọi, trừ khi `nfdEmitPlan`
  /// đã kích hoạt (F1 — chốt NFD sau lần gửi đầu có `backspaceCount > 0`).
  func emitPlan() -> EmitPlan {
    if let locked = wordBuffer.nfdEmitPlan {
      return locked
    }
    let kind = currentFieldKind()
    return EmitPlan(
      usesNFC: usesNFC(forFieldKind: kind),
      fieldIsBrowserChrome: isBrowserChrome(forFieldKind: kind)
    )
  }

  /// Kích hoạt chốt NFD (F1) sau lần gửi có backspace thật sự trên nhánh NFD `.webContent`.
  private func noteConsequentialNfdEmit(_ plan: EmitPlan, backspaceCount: Int) {
    guard backspaceCount > 0, !plan.usesNFC, wordBuffer.nfdEmitPlan == nil else { return }
    guard currentFieldKind() == .webContent else { return }
    wordBuffer.nfdEmitPlan = plan
  }

  /// Ghi nhận lần gửi đã xảy ra — chỉ cho test (`@testable import`).
  internal func recordConsequentialEmitForTests(_ replacement: EmitPlan.Replacement) {
    noteConsequentialNfdEmit(replacement.plan, backspaceCount: replacement.backspaceCount)
  }

  /// Dạng THÔ của `pop`, nhận trục rời (giữ cho test đối chiếu hai trục).
  /// Đường gõ thật phải dùng `pop(plan:)` trong `EmitPlan.swift`.
  public func pop(usesNFC: Bool) -> (Int, [Character]) {
    wordBuffer.pop(engine: engine, usesNFC: usesNFC, env: .current)
  }

  public func push(char: Character) {
    wordBuffer.push(char: char, engine: engine, env: .current)
  }

  // MARK: - Main Input Handler

  public func handleEvent(event: CGEvent) -> Unmanaged<CGEvent>? {
    let flags = event.flags
    let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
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

      if taskKey == .Space, applySpellDecisionAndAdvance(endingChar: " ", swallowEndingChar: true) {
        return nil
      }
      newWord(storePrevious: taskKey == .Space)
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
      let plan = emitPlan()
      if sendsViaAXDirect(plan), Focused.focusedTextHasSelection() {
        return passThrough(event)
      }
      let replacement = pop(plan: plan)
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
      enabled: Defaults[.autoCapitalizeEnabled]
    )
    if wordBuffer.keys.isEmpty {
      wordBuffer.firstLetterAutoCapitalized = didAutoCapitalize
    }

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

  // MARK: - Replacement Dispatch & Strategy

  /// Điểm gọi DUY NHẤT tới `EventSimulator.sendReplacement` trong toàn bộ `vkey/`.
  private func sendTypedReplacement(_ replacement: EmitPlan.Replacement) {
    let backspaceCount = replacement.backspaceCount
    let diffChars = replacement.diffChars
    noteConsequentialNfdEmit(replacement.plan, backspaceCount: backspaceCount)
    let strategy = effectiveTypingStrategy(
      plan: replacement.plan,
      backspaceCount: backspaceCount,
      diffCharCount: diffChars.count
    )
    EventSimulator.sendReplacement(
      backspaceCount: backspaceCount,
      diffChars: diffChars,
      strategy: strategy,
      normalizeToNFC: replacement.plan.usesNFC
    )
  }

  /// Quyết định chiến lược gửi phím cho một lần thay thế.
  /// Nhánh `bs <= 1 && diff <= 1 → .batch` giữ nguyên để tránh race "push" → "pussh",
  /// trừ các app trong `keepsCushionOnSmallDiffs` (Plume/Messenger hoặc user tự chọn mode).
  private func effectiveTypingStrategy(
    plan: EmitPlan,
    backspaceCount: Int,
    diffCharCount: Int
  ) -> SendingStrategy {
    let appStrategy = AppCompatibilityRegistry.getStrategy(for: activeApp)

    if sendsViaAXDirect(plan) {
      return .axDirect
    }
    if backspaceCount <= 1 && diffCharCount <= 1 {
      if AppCompatibilityRegistry.keepsCushionOnSmallDiffs(
        bundleId: activeApp, userMode: AppCompatibilityRegistry.userSendingMode(for: activeApp))
      {
        return appStrategy
      }
      return .batch
    }
    return appStrategy
  }

  private func sendsViaAXDirect(_ plan: EmitPlan) -> Bool {
    if case .axDirect = AppCompatibilityRegistry.getStrategy(for: activeApp) { return true }
    return plan.fieldIsBrowserChrome
  }

  // MARK: - Spell Decision & Macro Commit

  @discardableResult
  func applySpellDecisionAndAdvance(
    endingChar: Character,
    swallowEndingChar: Bool
  ) -> Bool {
    guard applySpellDecisionOnCommit(
      endingChar: endingChar,
      swallowEndingChar: swallowEndingChar
    ) else {
      return false
    }
    newWord(storePrevious: false)
    return true
  }

  /// Hành động thực thi ở phím kết từ, sau khi ánh xạ `SpellDecision` + chính sách "Từ lạ".
  enum CommitAction: Equatable {
    /// Không đụng tới chữ trên màn hình.
    case none
    /// Gõ lại chuỗi phím thô (đường `.restoreRawEnglish`).
    case restoreRaw(String)
    /// Thay chữ bằng một từ khác (đường `.suggest` / tự sửa từ lạ), đã khớp hoa/thường.
    case replace(String)
    /// Giữ chữ, báo HUD gợi ý (chế độ "Chỉ báo").
    case notify(word: String, suggestions: [String])
  }

  /// Quyết định + hành động cho từ đang gõ nếu xuống từ lúc này; `nil` khi không xét
  /// (rỗng, tắt kiểm chính tả, màn hình đã là phím thô). Không có hiệu ứng phụ.
  func pendingCommitAction() -> (decision: SpellDecision, action: CommitAction, needsRecovery: Bool)? {
    let rawInput = String(wordBuffer.keys)
    let current = wordBuffer.transformed
    guard !rawInput.isEmpty, !current.isEmpty else {
      return nil
    }
    guard Defaults[.spellCheckEnabled] else {
      return nil
    }
    if current == rawInput {
      return nil
    }

    let env = TypingEnvironment.current
    let needsRecovery = wordBuffer.wordState.needsRecovery(options: env.options)
      || wordBuffer.stopProcessing
    let decision = spellDecisionEngine.evaluate(
      rawInput: rawInput,
      transformed: current,
      needsRecovery: needsRecovery,
      config: .currentFromDefaults,
      unknownSyllable: unknownSyllableContext(rawInput: rawInput, env: env)
    )
    let action = commitAction(
      for: decision, rawInput: rawInput, current: current, policy: env.unknownSyllablePolicy)
    return (decision, action, needsRecovery)
  }

  private func unknownSyllableContext(rawInput: String, env: TypingEnvironment) -> UnknownSyllableContext {
    let method = typingMethod
    return UnknownSyllableContext(
      isRealSyllable: env.isRealSyllable,
      firstLetterAutoCapitalized: wordBuffer.firstLetterAutoCapitalized,
      suggestions: {
        // Gõ lại biến thể phím không được bị chặn giữa chừng bởi chính chính sách này.
        var replayEnv = env
        replayEnv.unknownSyllablePolicy = .restoreRaw
        return KeySpaceCorrector.candidates(
          keys: rawInput, method: method, env: replayEnv, isReal: env.isRealSyllable, limit: 3)
      }
    )
  }

  /// Ánh xạ quyết định → hành động. Với `.unknownVietnamese`:
  /// - `restoreRaw`, `blockWhileTyping` (xuống từ mà chưa thành âm tiết thật): trả phím thô;
  /// - `autoCorrect`: đúng MỘT gợi ý, chữ đã lên dấu, phím thô không phải từ tiếng Anh
  ///   đã biết → thay bằng gợi ý (giữ hoa/thường); không thì trả phím thô;
  /// - `notifyOnly`: giữ chữ, báo HUD với tối đa 3 gợi ý.
  private func commitAction(
    for decision: SpellDecision,
    rawInput: String,
    current: String,
    policy: UnknownSyllablePolicy
  ) -> CommitAction {
    switch decision {
    case .keepVietnamese, .keepRaw:
      return .none

    case .restoreRawEnglish(let restoredWord):
      return current == restoredWord ? .none : .restoreRaw(restoredWord)

    case .suggest(let suggestions):
      guard
        Defaults[.autoApplyHighConfidenceSuggestion],
        let top = suggestions.first,
        top.score >= 0.88
      else {
        return .none
      }
      return .replace(MacroExpander.matchCase(of: current, to: top.word))

    case .unknownVietnamese(let suggestions):
      switch policy {
      case .restoreRaw, .blockWhileTyping:
        return .restoreRaw(rawInput)
      case .autoCorrect:
        if suggestions.count == 1, let only = suggestions.first,
           SpellDecisionEngine.hasVietnameseDiacritic(current),
           !LexiconManager.shared.isEnglishWord(rawInput)
        {
          return .replace(MacroExpander.matchCase(of: current, to: only))
        }
        return .restoreRaw(rawInput)
      case .notifyOnly:
        return .notify(word: current, suggestions: Array(suggestions.prefix(3)))
      }
    }
  }

  @discardableResult
  private func applySpellDecisionOnCommit(
    endingChar: Character,
    swallowEndingChar: Bool
  ) -> Bool {
    guard let (decision, action, needsRecovery) = pendingCommitAction() else {
      return false
    }
    let rawInput = String(wordBuffer.keys)
    let current = wordBuffer.transformed

    var typoCorrectionApplied = false
    if case .unknownVietnamese = decision, case .replace = action {
      typoCorrectionApplied = true
    }
    UsageStatistics.shared.recordCommit(
      decision: decision,
      rawInput: rawInput,
      transformed: current,
      appBundleId: activeApp.isEmpty ? nil : activeApp,
      typoCorrectionApplied: typoCorrectionApplied,
      needsRecovery: needsRecovery
    )

    switch action {
    case .none:
      return false

    case .notify(let word, let suggestions):
      postUnknownSyllableNotice(word: word, suggestions: suggestions)
      return false

    case .restoreRaw(let restoredWord):
      let target = MacroExpander.commitReplacementTarget(
        word: restoredWord,
        endingChar: endingChar,
        includeEndingChar: swallowEndingChar
      )
      let plan = emitPlan()
      if sendsViaAXDirect(plan) {
        sendTypedReplacement(plan.replacement(from: current, to: target))
        return true
      }
      let source = EventSimulator.privateEventSource()
      let typed = plan.usesNFC
        ? target.precomposedStringWithCanonicalMapping
        : target
      EventSimulator.simulationQueueAsync {
        EventSimulator.sendOptionBackspace(source: source)
        usleep(10_000)
        EventSimulator.sendString(typed, source: source)
      }
      return true

    case .replace(let word):
      let target = MacroExpander.commitReplacementTarget(
        word: word,
        endingChar: endingChar,
        includeEndingChar: swallowEndingChar
      )
      sendTypedReplacement(emitPlan().replacement(from: current, to: target))
      return true
    }
  }

  /// Báo HUD từ lạ, giãn nhịp `unknownSyllableNoticeInterval`. Chỉ gọi callback (bên gắn
  /// tự đẩy sang main) — không chặn luồng event tap.
  private func postUnknownSyllableNotice(word: String, suggestions: [String]) {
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

  @discardableResult
  func expandMacroAndAdvance(endingChar: Character) -> Bool {
    guard expandMacroIfMatch(endingChar: endingChar) else { return false }
    newWord(storePrevious: false)
    return true
  }

  private func expandMacroIfMatch(endingChar: Character) -> Bool {
    guard Defaults[.macroEnabled] else { return false }

    let current = wordBuffer.transformed
    guard
      let target = MacroExpander.macroTarget(
        for: current,
        endingChar: endingChar,
        macros: MacroExpander.cachedMacros
      )
    else {
      return false
    }

    sendTypedReplacement(emitPlan().replacement(from: current, to: target))
    return true
  }

  // MARK: - Field Classification

  func usesNFCForFocusedField() -> Bool {
    usesNFC(forFieldKind: currentFieldKind())
  }

  func focusedFieldIsBrowserChrome() -> Bool {
    isBrowserChrome(forFieldKind: currentFieldKind())
  }

  private func currentFieldKind() -> Focused.FieldKind {
    focusedFieldKind
  }

  private func usesNFC(forFieldKind kind: Focused.FieldKind) -> Bool {
    if AppCompatibilityRegistry.usesNFCGraphemeStorage(bundleId: activeApp) { return true }
    switch kind {
    case .webContent, .unknown:
      return AppCompatibilityRegistry.isBrowserApp(bundleId: activeApp)
    case .nativePanel, .windowField:
      return true
    }
  }

  private func isBrowserChrome(forFieldKind kind: Focused.FieldKind) -> Bool {
    kind == .windowField
      && !AppCompatibilityRegistry.usesNFCGraphemeStorage(bundleId: activeApp)
  }
}
