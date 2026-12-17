//
//  WordBuffer.swift
//  vkey
//
//  Quản lý bộ đệm từ đang gõ, push/pop (Backspace), recovery mode và snapshot rollback.
//

import Foundation

/// WordBuffer manages the Vietnamese word state during typing.
/// It tracks the current word being typed, handles push/pop operations,
/// and manages recovery mode with a snapshot stack for multi-step rollback.
public struct WordBuffer {
  public init() {}

  public struct Snapshot {
    public let wordState: TiengVietState
    public let keys: [Character]
    public let transformed: String
    public let stopProcessing: Bool
    public let stoppedByEnglishWord: Bool
    public let ddToggleStage: Int

    public init(
      wordState: TiengVietState,
      keys: [Character],
      transformed: String,
      stopProcessing: Bool,
      stoppedByEnglishWord: Bool,
      ddToggleStage: Int = 0
    ) {
      self.wordState = wordState
      self.keys = keys
      self.transformed = transformed
      self.stopProcessing = stopProcessing
      self.stoppedByEnglishWord = stoppedByEnglishWord
      self.ddToggleStage = ddToggleStage
    }
  }

  public var keys: [Character] = []
  public var stopProcessing = false
  public var stoppedByEnglishWord = false
  public var lastTransformed = ""
  public var transformed = ""

  public var previousWordState: TiengVietState?

  /// v4.23: chuỗi phím GỐC của từ vừa commit, đi kèm `previousWordState`.
  /// Giữ cả phím dấu để lần Backspace kế tiếp replay không mất dấu.
  public var previousKeys: [Character] = []

  /// Ảnh chụp đầy đủ của từ vừa commit (gồm `transformed` đúng kiểu đặt dấu cũ/mới,
  /// cờ recovery, và `ddToggleStage`) để `pop` khi quay lại từ trước không bị lệch buffer.
  public var previousSnapshot: Snapshot?

  public var wordState = TiengVietState.empty

  /// Last valid snapshot for single-step rollback out of recovery mode.
  public var lastValidSnapshot: Snapshot?

  /// 1.9.7: stage flag cho anywhere `dd` → `đ` toggle trong recovery state.
  /// - 0 = none: nếu 'd' tới và transformed.last == 'd' → toggle ON.
  /// - 1 = toggle ON ('đ' đang hiển thị): nếu 'd' tới → toggle OFF.
  /// - 2 = toggle OFF ('dd' raw): subsequent 'd' đều no-op (frozen).
  public var ddToggleStage: Int = 0

  /// F1 (v4.25): chỉ chốt NHÁNH NFD sau lần gửi ĐẦU TIÊN có `backspaceCount > 0`
  /// trong từ trên `.webContent`. Không chốt NFC, không chốt ở phím 1.
  public var nfdEmitPlan: EmitPlan? = nil

  /// Chữ hoa đầu từ do `AutoCapitalizer` tự viết hoa đầu câu (đặt bởi `InputProcessor`
  /// trước phím đầu của từ). `false` + chữ đầu hoa = người gõ Shift/CapsLock → miễn trừ
  /// chính sách "Từ lạ" (tên riêng).
  public var firstLetterAutoCapitalized = false

  /// 6.0: người gõ đã chạm-thả phím bổ trợ "giữ nguyên từ" giữa từ này — xuống từ không
  /// kiểm tra chính tả, Từ lạ, tự sửa (`CommitPolicy.evaluate` trả `nil`), không chặn khi gõ.
  /// Sống tới hết từ (kể cả ⌫ trong từ); xoá khi từ rỗng hoặc sang từ mới.
  public var keepsAsTyped = false

  private static let impossible2LetterPrefixes: Set<String> = [
    "bl", "cl", "fl", "gl", "pl", "sl", "vl",
    "br", "cr", "dr", "fr", "gr", "pr", "wr",
    "st", "sm", "sn", "sp", "sc", "sk", "sw",
    // v4.23: "kr" đã gỡ để gõ tên riêng Tây Nguyên (Krông…).
    "tw", "dw", "sh", "ps", "pn", "ts", "kn",
    "bb", "cc", "ff", "gg", "hh", "jj", "kk", "ll",
    "mm", "nn", "pp", "qq", "rr", "ss", "tt", "vv",
    "xx", "zz",
  ]

  private static let impossible3LetterPrefixes: Set<String> = [
    "str", "thr", "phr", "chr", "sch", "scr", "spr",
  ]

  public func isImpossibleCluster(
    _ keys: [Character],
    engine: TypingMethod,
    options: EngineOptions
  ) -> Bool {
    guard !keys.isEmpty else { return false }

    // Rule 1: First letter cannot be f, j, z (or w for VNI) if allowed-zwjf is disabled
    // Gõ tắt (Telex): phụ âm đầu nhanh f/j được engine đổi thành ph/gi khi nguyên âm tới.
    let quickTelex = options.hasQuickTyping && !(engine is VNI)
    if !options.allowedZWJF, let firstChar = keys.first,
       !(quickTelex && QuickTelex.isQuickInitialCandidate(firstChar, options: options))
    {
      let lowerFirst = firstChar.lowercased()
      if lowerFirst == "f" || lowerFirst == "j" || lowerFirst == "z" {
        return true
      }
      if engine is VNI, lowerFirst == "w" {
        return true
      }
    }

    // Rule 2: Impossible 2-letter prefixes
    if keys.count >= 2 {
      let prefix2 = String(keys.prefix(2)).lowercased()
      // v2.13: khi allowedZWJF TẮT (Telex), w là phím dấu (w→ư, tw→tư, wr→ử)
      let wIsTelexMarkKey = !options.allowedZWJF && !(engine is VNI)
      if Self.impossible2LetterPrefixes.contains(prefix2),
        !(wIsTelexMarkKey && prefix2.contains("w")),
        !(quickTelex && QuickTelex.isInitialDouble(prefix2, options: options))
      {
        return true
      }
    }

    // Rule 3: Impossible 3-letter prefixes
    if keys.count >= 3 {
      let prefix3 = String(keys.prefix(3)).lowercased()
      if Self.impossible3LetterPrefixes.contains(prefix3) {
        return true
      }
      // Gõ tắt đúp gõ thêm lần ba (`ccc`): không phải phụ âm ghép, trả phím thô.
      if quickTelex, prefix3.dropFirst().allSatisfy({ $0 == prefix3.first }),
         QuickTelex.isInitialDouble(String(prefix3.prefix(2)), options: options)
      {
        return true
      }
    }

    return false
  }

  // MARK: - Word Lifecycle

  public mutating func newWord(storePrevious: Bool = false) {
    previousWordState = nil
    previousKeys = []
    previousSnapshot = nil
    if !wordState.isBlank || !keys.isEmpty {
      if storePrevious {
        previousWordState = wordState
        previousKeys = keys
        previousSnapshot = Snapshot(
          wordState: wordState,
          keys: keys,
          transformed: transformed,
          stopProcessing: stopProcessing,
          stoppedByEnglishWord: stoppedByEnglishWord,
          ddToggleStage: ddToggleStage
        )
      }
      wordState = .empty
    }

    keys = []
    lastValidSnapshot = nil
    stopProcessing = false
    stoppedByEnglishWord = false
    ddToggleStage = 0
    lastTransformed = ""
    transformed = ""
    nfdEmitPlan = nil
    firstLetterAutoCapitalized = false
    keepsAsTyped = false
  }

  // MARK: - Pop (Backspace)

  public mutating func pop(engine: TypingMethod, usesNFC: Bool, env: TypingEnvironment) -> (Int, [Character]) {
    lastTransformed = transformed

    // Từ đang hiện đúng chuỗi phím thô của một từ không phải tiếng Việt (khoá English).
    if stoppedByEnglishWord, transformed == String(keys), !keys.isEmpty {
      keys.removeLast()
      transformed = String(keys)
      lastValidSnapshot = nil
      ddToggleStage = 0
      if keys.isEmpty {
        stopProcessing = false
        stoppedByEnglishWord = false
        wordState = .empty
      } else {
        stopProcessing = true
        stoppedByEnglishWord = true
        // Cố ý `.default`, không phải `env.options` (giữ đúng hành vi cũ: `push(k)` không truyền options).
        wordState = Self.rawState(for: keys, options: .default)
      }
      return finishPop(usesNFC: usesNFC)
    }

    // Single-step rollback: recovery was caused by the latest keystroke
    if stopProcessing, let valid = lastValidSnapshot, keys.count == valid.keys.count + 1 {
      wordState = valid.wordState
      keys = valid.keys
      transformed = valid.transformed
      stopProcessing = valid.stopProcessing
      stoppedByEnglishWord = valid.stoppedByEnglishWord
      ddToggleStage = valid.ddToggleStage
      lastValidSnapshot = nil
      return finishPop(usesNFC: usesNFC)
    }

    // Normal pop: restore previous word on empty buffer
    if keys.isEmpty {
      keepsAsTyped = false
      if let prevSnap = previousSnapshot {
        wordState = prevSnap.wordState
        // Giữ fallback dựng từ `chuKhongDau` nếu caller chủ động xoá `previousKeys` (khoá P2).
        keys = previousKeys.isEmpty ? Array(wordState.chuKhongDau) : previousKeys
        transformed = prevSnap.transformed
        lastTransformed = transformed
        stopProcessing = prevSnap.stopProcessing
        stoppedByEnglishWord = prevSnap.stoppedByEnglishWord
        ddToggleStage = prevSnap.ddToggleStage
        previousSnapshot = nil
        previousWordState = nil
        previousKeys = []
        lastValidSnapshot = nil
      } else if let prev = previousWordState {
        var opts = env.options
        opts.typingMethod = engine.methodKind
        wordState = prev
        previousWordState = nil
        keys = previousKeys.isEmpty ? Array(wordState.chuKhongDau) : previousKeys
        previousKeys = []
        transformed = wordState.transformed(options: opts)
        lastTransformed = transformed
        stopProcessing = false
        stoppedByEnglishWord = false
        ddToggleStage = 0
        lastValidSnapshot = nil
      }
      return (0, [])  // Let OS handle the backspace that brought us here
    }

    // Replay-based pop: drop the last character of keys and replay from scratch
    let remainingKeys = Array(keys.dropLast())
    reconstructState(for: remainingKeys, engine: engine, env: env)
    if keys.isEmpty { keepsAsTyped = false }
    return finishPop(usesNFC: usesNFC)
  }

  /// Tính diff cho `pop`: nếu chỉ xoá đúng 1 ký tự thì trả `(0, [])` để OS tự xử lý.
  private func finishPop(usesNFC: Bool) -> (Int, [Character]) {
    let (numBackspaces, diffChars) = TextDiff.calcKeyStrokes(
      from: lastTransformed, to: transformed, usesNFC: usesNFC)
    if numBackspaces == 1 && diffChars.isEmpty {
      return (0, [])
    }
    return (numBackspaces, diffChars)
  }
}
