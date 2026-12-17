//
//  WordBuffer+Transitions.swift
//  vkey
//
//  Các bước chuyển trạng thái của push, replay, recovery và snapshot (tách từ WordBuffer.swift).
//

import Foundation

extension WordBuffer {
  // MARK: - Shared transitions (các bước của `push`)

  /// Khoá từ về chuỗi phím thô `raw` (recovery / khoá English).
  /// - `englishWord`: đặt `stoppedByEnglishWord` (không bao giờ xoá cờ này).
  /// - `char`: nếu có, nối phím vào `wordState` thô; `nil` khi `wordState` đã là kết quả engine.
  /// - `rollback`: nếu có, ghi làm `lastValidSnapshot`; `nil` thì giữ nguyên snapshot cũ.
  private mutating func lockToRaw(
    _ raw: String,
    englishWord: Bool,
    pushing char: Character?,
    rollback: Snapshot?,
    options: EngineOptions
  ) {
    stopProcessing = true
    if englishWord {
      stoppedByEnglishWord = true
    }
    transformed = raw
    if let char {
      wordState = wordState.push(char, options: options)
    }
    if let rollback {
      lastValidSnapshot = rollback
    }
  }

  /// State thô: từng phím nối thẳng vào `TiengVietState`, không qua engine.
  static func rawState(for keys: [Character], options: EngineOptions) -> TiengVietState {
    var rawOptions = options
    rawOptions.autoTypoCorrection = false
    var state = TiengVietState.empty
    for k in keys {
      state = state.push(k, options: rawOptions)
    }
    return state
  }

  /// Phím dấu vừa GỠ một dấu mà phím đặt dấu đó không gõ liền trước (`oot` + `o`,
  /// `tast` + `s`, VNI `o6t` + `6`). Engine đảo dấu theo trạng thái (`withMu` / `withTone`
  /// bật–tắt) nên coi phím đó là lần gõ thứ hai, còn huỷ dấu gõ đúp
  /// (`engine.shouldStopProcessing`, `stopOnEngineCancel`) chỉ nhận cặp phím liền nhau —
  /// phím bị nuốt: `ooto` → "ot", rồi `ootoo` → "ôt" (mất 2 phím). Các phím đó không còn
  /// là một âm tiết nên `push` xử lý như recovery: khoá phím thô, ⌫ về lại chữ trước.
  /// Gỡ dấu do phím liền trước (`ooo`, `tass`, VNI `o66`) vẫn là huỷ dấu gõ đúp.
  static func removesNonAdjacentMark(
    from old: TiengVietState,
    to new: TiengVietState,
    appliedMark: Bool,
    keys: ArraySlice<Character>
  ) -> Bool {
    guard appliedMark, keys.count >= 2, removesMark(from: old, to: new) else { return false }
    let last = keys[keys.endIndex - 1].lowercased()
    let previous = keys[keys.endIndex - 2].lowercased()
    return last != previous
  }

  /// Phím vừa gỡ hẳn dấu mũ/móc/trăng hoặc dấu thanh (không phải đổi sang dấu khác).
  static func removesMark(from old: TiengVietState, to new: TiengVietState) -> Bool {
    (old.dauMu != .khongMu && new.dauMu == .khongMu)
      || (old.dauThanh != .bang && new.dauThanh == .bang)
  }

  /// Gõ đúp huỷ dấu (`engine.shouldStopProcessing`): dừng xử lý, và nối phím thô
  /// khi lần huỷ không làm chuỗi dài thêm (J2, xem `shouldAppendRawKey`).
  private mutating func stopOnEngineCancel(
    keyStr: String,
    char: Character,
    previousTransformed: String,
    engine: TypingMethod,
    options: EngineOptions
  ) {
    guard engine.shouldStopProcessing(keyStr: keyStr) else { return }
    stopProcessing = true
    if WordBuffer.shouldAppendRawKey(
      newTransformed: transformed,
      oldTransformed: previousTransformed
    ) {
      transformed.append(char)
      wordState = wordState.push(char, options: options)
    }
  }

  /// Chính sách "Chặn khi gõ": trạng thái sạch vừa qua engine (`transformed` đã cập nhật)
  /// mà không còn đường tới âm tiết thật → khoá phím thô như recovery. Không chặn khi:
  /// - phím vừa gõ là phím huỷ dấu của engine, hoặc lặp đúng phím trước (`aa`, `oo`, `ww`…
  ///   có thể bị phím thứ ba huỷ: `chuwaaa` → `chưaaa` giữ nguyên) — chờ phím kế; lúc
  ///   xuống từ chữ vẫn bị trả phím thô nếu chưa thành âm tiết thật;
  /// - chữ không có dấu, hoặc không phải một âm tiết sạch / thuộc miễn trừ (`UnknownSyllableRules`).
  private func shouldBlockUnreachable(
    keyStr: String,
    engine: TypingMethod,
    env: TypingEnvironment
  ) -> Bool {
    guard !keepsAsTyped,
          env.unknownSyllablePolicy == .blockWhileTyping,
          !env.allowsOutOfDictionarySyllables,
          VietnameseText.hasDiacritic(transformed),
          !engine.shouldStopProcessing(keyStr: keyStr)
    else { return false }
    let lower = Array(keyStr.lowercased())
    if lower.count >= 2, lower[lower.count - 1] == lower[lower.count - 2] { return false }
    guard UnknownSyllableRules.isCandidate(
      transformed, firstLetterAutoCapitalized: firstLetterAutoCapitalized)
    else { return false }
    return !env.canReachSyllable(transformed)
  }

  /// 1.9.7: anywhere-dd toggle trong recovery state (CHỈ Telex; VNI dùng phím `9`).
  /// Trả `true` nếu ký tự đã được tiêu thụ bởi cơ chế toggle `dd` ↔ `đ`.
  private mutating func applyRecoveryDDToggle(
    char: Character,
    engine: TypingMethod,
    options: EngineOptions
  ) -> Bool {
    guard engine.methodKind == .Telex else { return false }
    if char == "d" || char == "D" {
      switch ddToggleStage {
      case 0:
        if let last = transformed.last, last == "d" || last == "D" {
          // Chặn toggle thành `"dđ"` khi chuỗi đã kết thúc bằng `dd` (vd sau huỷ `ddd` → `dd`,
          // gõ tiếp `d` thứ tư ra `ddd` như `aaaa` → `aaa`, không biến thành `dđ`).
          let secondLast = transformed.count >= 2 ? transformed.dropLast().last : nil
          if secondLast == "d" || secondLast == "D" {
            return false
          }
          let lastIsUpper = last == "D"
          transformed.removeLast()
          transformed.append(lastIsUpper ? "Đ" : "đ")
          ddToggleStage = 1
          wordState = wordState.push(char, options: options)
          return true
        }
      case 1:
        if let last = transformed.last, last == "đ" || last == "Đ" {
          let wasUpper = last == "Đ"
          transformed.removeLast()
          transformed.append(contentsOf: wasUpper ? "DD" : "dd")
          ddToggleStage = 2
          wordState = wordState.push(char, options: options)
          return true
        }
      case 2:
        wordState = wordState.push(char, options: options)
        return true
      default:
        break
      }
    } else {
      ddToggleStage = 0
    }
    return false
  }

  // MARK: - Replay (Backspace)

  /// Dựng lại state từ đầu cho `replayedKeys` bằng chính `push` — xoá lùi luôn ra đúng
  /// kết quả gõ lại các phím còn lại (kể cả nhánh mở khoá English `wasOnlyEnglishRestored`
  /// và `dd`→`đ` giữa từ). Giữ `lastTransformed` (để `pop` tính diff), `nfdEmitPlan`,
  /// `firstLetterAutoCapitalized` và từ trước (`previousWordState`/`previousKeys`).
  public mutating func reconstructState(for replayedKeys: [Character], engine: TypingMethod, env: TypingEnvironment) {
    let savedLastTransformed = lastTransformed
    keys = []
    stopProcessing = false
    stoppedByEnglishWord = false
    wordState = .empty
    lastValidSnapshot = nil
    ddToggleStage = 0
    transformed = ""
    for k in replayedKeys {
      push(char: k, engine: engine, env: env)
    }
    lastTransformed = savedLastTransformed
  }

  // MARK: - Push (New Character)

  public mutating func push(char: Character, engine: TypingMethod, env: TypingEnvironment) {
    var options = env.options
    options.typingMethod = engine.methodKind
    // Rollback chỉ về một state chưa recovery: tránh dựng Snapshot trên đường recovery thuần.
    let rollback: Snapshot? = stopProcessing ? nil : Snapshot(
      wordState: wordState,
      keys: keys,
      transformed: transformed,
      stopProcessing: stopProcessing,
      stoppedByEnglishWord: stoppedByEnglishWord,
      ddToggleStage: ddToggleStage
    )

    keys.append(char)
    lastTransformed = transformed

    if engine.methodKind == .Telex,
       (char == "d" || char == "D"),
       ddToggleStage == 0,
       transformed.count >= 2,
       let lastChar = transformed.last,
       lastChar == "d" || lastChar == "D",
       let secondLast = transformed.dropLast().last,
       secondLast != "d" && secondLast != "D" {
      let lastIsUpper = lastChar == "D"
      transformed.removeLast()
      transformed.append(lastIsUpper ? "Đ" : "đ")
      ddToggleStage = 1
      wordState = wordState.push(char, options: options)
      if !stopProcessing {
        stopProcessing = true
        if let rollback {
          lastValidSnapshot = rollback
        }
      }
      return
    }

    // Đường nhanh recovery thuần (không phải khoá tiếng Anh): bỏ dựng `String(keys)` và `lowercased()`.
    if stopProcessing && !stoppedByEnglishWord {
      if applyRecoveryDDToggle(char: char, engine: engine, options: options) {
        return
      }
      transformed.append(char)
      wordState = wordState.push(char, options: options)
      return
    }

    let rawKeys = String(keys)
    let keysStr = rawKeys.lowercased()
    let wasOnlyEnglishRestored = stopProcessing && stoppedByEnglishWord
      && !Telex.doubledToneSuffixes.contains { keysStr.contains($0) }

    if stopProcessing && !wasOnlyEnglishRestored {
      if applyRecoveryDDToggle(char: char, engine: engine, options: options) {
        return
      }
      transformed.append(char)
      wordState = wordState.push(char, options: options)
      return
    }

    if wasOnlyEnglishRestored {
      replayAfterEnglishRestore(
        rawKeys: rawKeys, keysStr: keysStr, char: char,
        rollback: rollback, engine: engine, env: env)
      return
    }

    let isPossibleToneCancel = wordState.dauThanh != .bang
      && TiengViet.toneForKey(char, method: engine.methodKind) != nil

    if !isPossibleToneCancel, env.isInstantRestoreEnglish(keysStr),
       (Telex.doubledToneSuffixes.contains { keysStr.contains($0) }
        || !Self.toneKeyCompletesVietnameseWord(char: char, state: wordState, engine: engine, env: env)) {
      lockToRaw(rawKeys, englishWord: true, pushing: char, rollback: rollback, options: options)
      return
    }

    if isImpossibleCluster(keys, engine: engine, options: options) {
      lockToRaw(rawKeys, englishWord: false, pushing: char, rollback: rollback, options: options)
      return
    }

    let stateBeforeKey = wordState
    let result = engine.push(char: char, state: wordState, options: options)
    wordState = result.state

    if isPossibleToneCancel, wordState.dauThanh == .bang, keys.count >= 4,
       env.isInstantRestoreEnglish(keysStr) {
      applyToneCancelEnglishLock(fullKeys: keys, lastChar: char, options: options)
      return
    }

    if Self.removesNonAdjacentMark(
      from: stateBeforeKey, to: wordState, appliedMark: result.appliedMark, keys: keys[...])
    {
      lockToRaw(rawKeys, englishWord: false, pushing: nil, rollback: rollback, options: options)
      wordState = Self.rawState(for: keys, options: options)
      return
    }

    if wordState.needsRecovery(options: options) {
      lockToRaw(rawKeys, englishWord: false, pushing: nil, rollback: rollback, options: options)
    } else {
      transformed = wordState.transformed(options: options)
      lastValidSnapshot = nil
      if shouldBlockUnreachable(keyStr: rawKeys, engine: engine, env: env) {
        lockToRaw(rawKeys, englishWord: false, pushing: nil, rollback: rollback, options: options)
        wordState = Self.rawState(for: keys, options: options)
        return
      }
    }

    stopOnEngineCancel(
      keyStr: rawKeys, char: char, previousTransformed: lastTransformed,
      engine: engine, options: options)
  }

  /// Phát lại toàn bộ `keys` khi người dùng gõ thêm sau một từ vừa bị khoá tiếng Anh
  /// (`wasOnlyEnglishRestored`): nếu ghép thành âm tiết Việt hợp lệ thì mở khoá, ngược lại
  /// khoá về phím thô.
  private mutating func replayAfterEnglishRestore(
    rawKeys: String,
    keysStr: String,
    char: Character,
    rollback: Snapshot?,
    engine: TypingMethod,
    env: TypingEnvironment
  ) {
    var options = env.options
    options.typingMethod = engine.methodKind
    stopProcessing = false
    stoppedByEnglishWord = false
    wordState = .empty
    var replayValid = true
    var lastKeyRemovedMark = false
    for i in keys.indices {
      let before = wordState
      let result = engine.push(char: keys[i], state: wordState, options: options)
      wordState = result.state
      if wordState.needsRecovery(options: options)
        || Self.removesNonAdjacentMark(
          from: before, to: wordState, appliedMark: result.appliedMark, keys: keys[...i])
      {
        replayValid = false
        break
      }
      lastKeyRemovedMark = result.appliedMark
        && (Self.removesMark(from: before, to: wordState) || (before.gachD && !wordState.gachD))
    }
    if replayValid, lastKeyRemovedMark {
      // Phím huỷ dấu gõ đúp (`toto` + `o`, `see` + `e`, `data` + `a`): vòng phát lại đọc
      // phím trước là phím dấu ("tôt"), nhưng màn hình đang hiện phím thô, chưa từng có
      // dấu đó để huỷ. `stopOnEngineCancel` so chữ đã huỷ ("tot") với chữ thô đang hiện
      // ("toto"), khác độ dài nên không nối phím huỷ: mất phím (`totoo` → "tot"). Nối
      // phím thô như cặp phím thanh gõ đúp (`off`, `tests` + `s`) vẫn làm; các phím sau
      // nối thô (không phát lại nữa), ⌫ về lại chữ tiếng Anh.
      lockToRaw(rawKeys, englishWord: false, pushing: nil, rollback: nil, options: options)
      wordState = Self.rawState(for: keys, options: options)
      return
    }
    if replayValid && !wordState.needsRecovery(options: options) {
      transformed = wordState.transformed(options: options)
      lastValidSnapshot = nil
      stopOnEngineCancel(
        keyStr: rawKeys, char: char, previousTransformed: lastTransformed,
        engine: engine, options: options)
      let lastKeyIsToneKey = keys.last.map {
        TiengViet.toneForKey($0, method: engine.methodKind) != nil
      } ?? false
      if env.isInstantRestoreEnglish(keysStr),
         !(lastKeyIsToneKey && wordState.dauThanh != .bang
           && transformed.count >= 2
           && env.isVietnameseWord(transformed)) {
        // Cố ý không đặt `stoppedByEnglishWord` (giữ hành vi cũ), nhưng phải đồng bộ lại
        // `wordState` về phím thô để không còn giữ dấu ma từ vòng replay.
        lockToRaw(rawKeys, englishWord: false, pushing: nil, rollback: rollback, options: options)
        wordState = Self.rawState(for: keys, options: options)
      }
    } else {
      lockToRaw(rawKeys, englishWord: false, pushing: nil, rollback: nil, options: options)
      wordState = Self.rawState(for: keys, options: options)
    }
  }

  /// 2.0.2 (J2): quyết định có append raw key vào `transformed` không sau khi
  /// `engine.shouldStopProcessing(...)` return true.
  public static func shouldAppendRawKey(newTransformed: String, oldTransformed: String) -> Bool {
    guard newTransformed.count == oldTransformed.count else { return false }
    let nfdNew = newTransformed.decomposedStringWithCanonicalMapping.unicodeScalars.count
    let nfdOld = oldTransformed.decomposedStringWithCanonicalMapping.unicodeScalars.count
    return nfdNew <= nfdOld
  }

  public mutating func applyToneCancelEnglishLock(
    fullKeys: [Character],
    lastChar: Character,
    options: EngineOptions
  ) {
    lockToRaw(
      String(fullKeys), englishWord: true, pushing: lastChar,
      rollback: Self.rawEnglishPrefixSnapshot(fullKeys: fullKeys, options: options),
      options: options)
  }

  /// Raw-keys prefix snapshot cho single-step rollback sau tone-cancel EN lock.
  public static func rawEnglishPrefixSnapshot(
    fullKeys: [Character],
    options: EngineOptions
  ) -> Snapshot {
    let prefixKeys = Array(fullKeys.dropLast())
    return Snapshot(
      wordState: rawState(for: prefixKeys, options: options),
      keys: prefixKeys,
      transformed: String(prefixKeys),
      stopProcessing: true,
      stoppedByEnglishWord: true
    )
  }

  public static func toneKeyCompletesVietnameseWord(
    char: Character,
    state: TiengVietState,
    engine: TypingMethod,
    env: TypingEnvironment
  ) -> Bool {
    guard TiengViet.toneForKey(char, method: engine.methodKind) != nil else { return false }
    var options = env.options
    options.typingMethod = engine.methodKind
    let result = engine.push(char: char, state: state, options: options)
    guard !result.state.needsRecovery(options: options) else { return false }
    let word = result.state.transformed(options: options)
    return word.count >= 2 && env.isVietnameseWord(word)
  }
}
