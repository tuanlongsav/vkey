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

  // MARK: - Ngữ cảnh bên trái cho tự sửa

  /// Tối đa 2 từ tiếng Việt vừa xuống bằng Space (cũ → mới, chữ thường, NFC), đúng chữ
  /// cuối cùng trên màn hình. Xoá khi gặp dấu câu, Enter/Tab, phím di chuyển, ⌫ lùi qua
  /// ranh giới từ, phím tắt, click chuột / đổi app (mọi `newWord()` không giữ ngữ cảnh).
  private(set) var leftContext: [String] = []

  // MARK: - ⌫ hoàn tác tự sửa

  /// Lần tự thay vừa xảy ra ở phím Space: ⌫ ngay phím kế tiếp sẽ trả lại chữ cũ.
  struct AutoCorrectUndo: Equatable {
    /// Chữ trên màn hình trước khi sửa (không gồm dấu cách).
    let shownBefore: String
    /// Chuỗi phím thô của từ đó.
    let rawKeys: String
    /// Chữ đã sửa (chữ thường) — cho nhật ký.
    let corrected: String
    /// Chữ đang trên màn hình sau khi sửa (gồm dấu cách đã nuốt).
    let shownAfter: String
  }

  private(set) var pendingUndo: AutoCorrectUndo?
  /// Từ đang gõ là từ vừa hoàn tác: không tự sửa lại nó.
  private(set) var typoCorrectionSuppressed = false

  /// Danh sách chữ đã hoàn tác (Set, dựng lại khi Defaults đổi).
  private static let typoExceptionsCache = DefaultsDerivedCache<Set<String>>(.typoCorrectionExceptions) {
    Set(Defaults[.typoCorrectionExceptions].map { $0.lowercased() })
  }

  static let maxTypoCorrectionExceptions = 500

  /// Thêm `raw` vào danh sách chữ không tự sửa (giữ ≤ 500, mới nhất cuối).
  static func rememberTypoCorrectionException(_ raw: String) {
    let key = raw.lowercased()
    guard !key.isEmpty else { return }
    var list = Defaults[.typoCorrectionExceptions].filter { $0.lowercased() != key }
    list.append(key)
    if list.count > maxTypoCorrectionExceptions {
      list.removeFirst(list.count - maxTypoCorrectionExceptions)
    }
    Defaults[.typoCorrectionExceptions] = list
  }

  /// ⌫ ngay sau khi tự sửa: thay chữ đã sửa (kèm dấu cách) bằng đúng chữ cũ, dựng lại từ
  /// đang gõ từ phím thô và không tự sửa lại từ đó; nhớ chuỗi phím để lần sau khỏi sửa.
  private func performAutoCorrectUndo(_ undo: AutoCorrectUndo) {
    sendTypedReplacement(emitPlan().replacement(from: undo.shownAfter, to: undo.shownBefore))
    newWord()
    for c in undo.rawKeys { push(char: c) }
    typoCorrectionSuppressed = true
    Self.rememberTypoCorrectionException(undo.rawKeys)
    UsageStatistics.shared.recordTypoUndo(raw: undo.rawKeys, corrected: undo.corrected)
  }

  private func pushLeftContext(_ word: String?) {
    guard let word else {
      leftContext.removeAll()
      return
    }
    let token = word.nfcDictionaryToken
    guard !token.isEmpty, AutocorrectDictionary.shared.containsSyllable(token) else {
      leftContext.removeAll()
      return
    }
    leftContext.append(token)
    if leftContext.count > 2 { leftContext.removeFirst(leftContext.count - 2) }
  }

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
      pendingUndo = nil
    }
    typoCorrectionSuppressed = false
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
    // Trạng thái chờ hoàn tác chỉ sống đúng một phím.
    let undo = pendingUndo
    pendingUndo = nil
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
      if taskKey == .Space {
        let committed = wordBuffer.transformed
        newWord(storePrevious: true, keepContext: true)
        pushLeftContext(committed)
      } else {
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
      if wordBuffer.keys.isEmpty { leftContext.removeAll() }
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
    let env = TypingEnvironment.current
    let ranking = typoRanking(rawInput: rawInput, env: env)
    let typoAllowed = !typoCorrectionSuppressed
      && Self.isTypoCorrectionShape(rawInput, method: typingMethod)
      && !Self.typoExceptionsCache.value.contains(rawInput.lowercased())
    let typo = typoAllowed ? TypoContext(correction: ranking.value) : nil

    if current == rawInput {
      // Màn hình đã là phím thô; chỉ còn xét gõ lặp phím (`thhanhf` → "thành"). Không có
      // phím lặp thì khỏi xếp hạng (mọi từ tiếng Anh / mã lạ đều qua đây).
      guard typo != nil, KeySpaceCorrector.hasRepeatedKey(
        Array(rawInput), markKeys: KeySpaceCorrector.markKeys(for: typingMethod))
      else { return nil }
      let userCapitalized = (rawInput.first?.isUppercase ?? false)
        && !wordBuffer.firstLetterAutoCapitalized
        && !rawInput.allSatisfy { !$0.isLowercase }
      guard let decision = spellDecisionEngine.unchangedRawTypoDecision(
        rawInput: rawInput, config: .currentFromDefaults, typo: typo,
        firstLetterUserCapitalized: userCapitalized)
      else { return nil }
      let action = commitAction(
        for: decision, rawInput: rawInput, current: current, policy: env.unknownSyllablePolicy)
      return (decision, action, true)
    }

    let needsRecovery = wordBuffer.wordState.needsRecovery(options: env.options)
      || wordBuffer.stopProcessing
    let decision = spellDecisionEngine.evaluate(
      rawInput: rawInput,
      transformed: current,
      needsRecovery: needsRecovery,
      config: .currentFromDefaults,
      unknownSyllable: unknownSyllableContext(env: env, ranking: ranking, allowAutoCorrect: typoAllowed),
      typo: typo
    )
    var action = commitAction(
      for: decision, rawInput: rawInput, current: current, policy: env.unknownSyllablePolicy)
    // Từ vừa ⌫ hoàn tác: người gõ đã chọn giữ đúng chữ này — chính sách "Từ lạ" không
    // được đổi nó sang phím thô.
    if typoCorrectionSuppressed, case .unknownVietnamese = decision, case .restoreRaw = action {
      action = .none
    }
    return (decision, action, needsRecovery)
  }

  private func unknownSyllableContext(
    env: TypingEnvironment, ranking: LazyBox<TypoCorrector.Result>, allowAutoCorrect: Bool
  ) -> UnknownSyllableContext {
    UnknownSyllableContext(
      isRealSyllable: env.isRealSyllable,
      firstLetterAutoCapitalized: wordBuffer.firstLetterAutoCapitalized,
      suggestions: { Array(ranking.value().words.prefix(3)) },
      // Chính sách "Tự sửa" của từ lạ: một ứng viên duy nhất (luật cũ), hoặc lỗi gõ lặp
      // phím đã xếp hạng chắc chắn. Bỏ / đảo phím khác khi có nhiều ứng viên thì không đoán.
      suggestionsAreConfident: {
        guard allowAutoCorrect else { return false }
        let r = ranking.value()
        return r.candidates.count == 1 || (r.isConfident && r.best?.edit.isRepeatedKey == true)
      }
    )
  }

  /// Xếp hạng ứng viên sửa cho `rawInput` — tính lười, nhiều lần đọc chỉ tính một lần.
  private func typoRanking(rawInput: String, env: TypingEnvironment) -> LazyBox<TypoCorrector.Result> {
    let method = typingMethod
    let context = leftContext
    return LazyBox {
      // Gõ lại biến thể phím không được bị chặn giữa chừng bởi chính sách "Từ lạ".
      var replayEnv = env
      replayEnv.unknownSyllablePolicy = .restoreRaw
      return TypoCorrector.rank(
        keys: rawInput, method: method, env: replayEnv, leftContext: context, lookup: .current)
    }
  }

  private static func replacedWord(_ action: CommitAction) -> String? {
    if case .replace(let word) = action { return word }
    return nil
  }

  /// Gợi ý Levenshtein đủ chắc để tự thay: điểm ≥ 0.88 VÀ hơn hạng 2 rõ ràng. Nhiều từ cùng
  /// dạng bỏ dấu (`mẳ` → ma/mà/má/mã/mạ cùng 1.0) thì không đoán.
  static func uniqueConfidentSuggestion(_ suggestions: [SuggestionCandidate]) -> SuggestionCandidate? {
    guard let top = suggestions.first, top.score >= 0.88 else { return nil }
    if suggestions.count >= 2, top.score - suggestions[1].score < 0.05 { return nil }
    return top
  }

  /// Hình dạng phím thô được phép tự sửa: ≥ 3 phím; Telex chỉ chữ cái, VNI chữ cái + số;
  /// không camelCase (chỉ cho chữ thường, VIẾT HOA hết, hoặc Hoa đầu).
  static func isTypoCorrectionShape(_ raw: String, method: TypingMethods) -> Bool {
    guard raw.count >= 3 else { return false }
    let allowed: (Character) -> Bool = method == .VNI
      ? { $0.isLetter || $0.isASCII && $0.isNumber }
      : { $0.isLetter }
    guard raw.allSatisfy(allowed) else { return false }
    let letters = raw.filter(\.isLetter)
    let restLower = letters.dropFirst().allSatisfy { !$0.isUppercase }
    let allUpper = letters.allSatisfy { !$0.isLowercase }
    return restLower || allUpper
  }

  /// Ánh xạ quyết định → hành động. Với `.unknownVietnamese`:
  /// - `restoreRaw`, `blockWhileTyping` (xuống từ mà chưa thành âm tiết thật): trả phím thô;
  /// - `autoCorrect`: gợi ý đầu đã xếp hạng chắc chắn (`confident`), chữ đã lên dấu, phím
  ///   thô không phải từ tiếng Anh đã biết → thay bằng gợi ý (giữ hoa/thường); không thì
  ///   trả phím thô;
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
      guard Defaults[.autoApplyHighConfidenceSuggestion],
            let top = Self.uniqueConfidentSuggestion(suggestions)
      else {
        return .none
      }
      return .replace(MacroExpander.matchCase(of: current, to: top.word))

    case .correctTypo(let word):
      return .replace(MacroExpander.matchCase(of: current, to: word))

    case .unknownVietnamese(let suggestions, let confident):
      switch policy {
      case .restoreRaw, .blockWhileTyping:
        return .restoreRaw(rawInput)
      case .autoCorrect:
        if confident, let only = suggestions.first,
           VietnameseText.hasDiacritic(current),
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

    var typoCorrectionApplied = false
    if case .replace = action {
      switch decision {
      case .unknownVietnamese, .correctTypo: typoCorrectionApplied = true
      default: break
      }
    }
    UsageStatistics.shared.recordCommit(
      decision: decision,
      rawInput: rawInput,
      transformed: current,
      appBundleId: activeApp.isEmpty ? nil : activeApp,
      typoCorrectionApplied: typoCorrectionApplied,
      needsRecovery: needsRecovery,
      correctedTo: typoCorrectionApplied ? Self.replacedWord(action)?.lowercased() : nil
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
      if sendsViaAXDirect(plan) {
        sendTypedReplacement(plan.replacement(from: current, to: target))
        return .some(nil)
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
        pendingUndo = AutoCorrectUndo(
          shownBefore: current, rawKeys: rawInput, corrected: word.lowercased(), shownAfter: target)
      }
      return .some(word)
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

/// Giá trị tính lười, nhớ sau lần đọc đầu (dùng trong một lần xét phím kết từ).
final class LazyBox<Value> {
  private var cached: Value?
  private let make: () -> Value

  init(_ make: @escaping () -> Value) { self.make = make }

  func value() -> Value {
    if let cached { return cached }
    let v = make()
    cached = v
    return v
  }
}
