import Defaults
import XCTest

@testable import VKeyCore
@testable import vkey

/// Khung gõ dùng chung cho các bộ ĐO (`Measurements/`): đặt `Defaults` về mặc định sản phẩm,
/// gõ một ca qua `InputProcessor` thật (Space thật qua `handleEvent`) và dựng lại "màn hình"
/// từ `EventSimulator.drainRecordedOutputForTests()`. Cùng cách làm của
/// `TypoPhraseMeasurementTests` (bộ đó giữ bản riêng để không đổi hành vi đã đo).
enum MeasurementTyping {
  static let spaceKey: UInt16 = 49

  /// Đường ghi báo cáo / tệp ca của bộ đo: `/tmp/<name>`, hoặc `<thư mục>/<name>` khi đặt
  /// `TEST_RUNNER_VKEY_MEASURE_OUT_DIR` — để chạy song song nhiều bản (worktree) mà không ghi đè
  /// báo cáo của nhau.
  static func outputPath(_ name: String) -> String {
    let dir = ProcessInfo.processInfo.environment["VKEY_MEASURE_OUT_DIR"].flatMap { $0.isEmpty ? nil : $0 }
      ?? "/tmp"
    return (dir as NSString).appendingPathComponent(name)
  }

  /// Chỉ chạy khi `TEST_RUNNER_VKEY_MEASURE=1`.
  static func requireMeasureEnabled() throws {
    guard ProcessInfo.processInfo.environment["VKEY_MEASURE"] == "1" else {
      throw XCTSkip("Bộ đo chỉ chạy khi TEST_RUNNER_VKEY_MEASURE=1")
    }
  }

  /// Mặc định của sản phẩm; tín hiệu cá nhân (thống kê thật của máy) và macro người dùng tắt để
  /// số đo tất định. Ghim (`PinnedDefaults`, miền tạm của tiến trình) MỌI khoá đường gõ đọc —
  /// không chỉ khoá bộ đo đổi — vì miền `dev.longht.vkey.dev` dùng chung với mọi lượt test
  /// khác trên máy: test chạy song song ở worktree khác bật/tắt `allowed-zwjf` từng làm vài ca
  /// đổi kết quả giữa chừng, và khoá bỏ ngỏ thì đọc giá trị ai đó để lại. Không ghi miền bền.
  /// Trả bộ ghim để `restore()` ở `tearDown`.
  static func applyMeasurementDefaults() -> PinnedDefaults {
    let pins = PinnedDefaults()
    // Bộ đo đặt khác mặc định (hoặc chốt cho rõ).
    pins.pin(.autoTypoCorrection, true)
    pins.pin(.newStyleTonePlacement, true)
    pins.pin(.freeMarkModeEnabled, false)
    pins.pin(.allowedZWJF, true)
    pins.pin(.spellCheckEnabled, true)
    pins.pin(.englishAutoRestoreEnabled, true)
    pins.pin(.restorePolicy, .vietnameseFirst)
    pins.pin(.useEnVnReference, true)
    pins.pin(.userAllowWords, [])
    pins.pin(.userDenyWords, [])
    pins.pin(.userKeepWords, [])
    pins.pin(.statisticsEnabled, false)
    pins.pin(.typoCorrectionExceptions, [])
    pins.pin(.typoUndoOnce, [])
    pins.pin(.macroEnabled, false)
    pins.pin(.macros, [])
    // Còn lại: mặc định khai báo của sản phẩm (đọc ở `EngineOptions`, `HotPathFlags`,
    // `SpellDecisionConfig`, `TypoCorrector.Lookup`, `LexiconManager`, `ReplacementSender`).
    pins.pinDefault(.suggestionEnabled)
    pins.pinDefault(.autoApplyHighConfidenceSuggestion)
    pins.pinDefault(.personalDictionaryEnabled)
    pins.pinDefault(.unknownSyllablePolicy)
    pins.pinDefault(.quickInitialDoubles)
    pins.pinDefault(.quickConsonants)
    pins.pinDefault(.phraseRetroCorrection)
    pins.pinDefault(.adjacentKeyCorrection)
    pins.pinDefault(.realWordHabitCorrection)
    pins.pinDefault(.autoCapitalizeEnabled)
    pins.pinDefault(.keepWordModifier)
    pins.pinDefault(.modifierOnlyToggleHotkey)
    pins.pinDefault(.smartSwitchEnabled)
    pins.pinDefault(.typingMethod)
    pins.pinDefault(.appSendingModes)
    pins.apply()
    AutocorrectDictionary.shared.warmUp()
    return pins
  }

  struct Outcome {
    /// Chữ gõ ra thô (chưa xuống từ); ca sửa ngược: từ trước như đã hiện.
    let rawTyped: String
    /// Chữ cuối trên màn hình sau Space; ca sửa ngược: hai từ cuối.
    let final: String
    let rawTypedIsRealSyllable: Bool
  }

  /// `true` khi Space đi tiếp tới app (vkey không thay gì).
  @discardableResult
  static func pressSpace(_ p: InputProcessor) -> Bool {
    let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(spaceKey), keyDown: true)!
    event.flags = []
    return p.handleEvent(event: event) != nil
  }

  /// Dựng lại chữ trên màn hình từ các lần phát phím đã ghi, bắt đầu từ `shown` (một từ).
  static func screen(after output: [EventSimulator.RecordedOutput], from shown: String) -> String {
    var screen = Array(shown.precomposedStringWithCanonicalMapping)
    for entry in output {
      switch entry {
      case .replacement(let bs, let text, _, _):
        screen.removeLast(min(bs, screen.count))
        screen.append(contentsOf: text.precomposedStringWithCanonicalMapping)
      case .backspace(let n):
        screen.removeLast(min(n, screen.count))
      case .optionBackspace:
        screen.removeAll()
      case .string(let s):
        screen.append(contentsOf: s.precomposedStringWithCanonicalMapping)
      }
    }
    return String(screen).trimmingCharacters(in: .whitespaces).precomposedStringWithCanonicalMapping
  }

  /// Gõ `context` (mỗi từ kết bằng Space thật) rồi `raw` + Space; chữ cuối là từ cuối trên màn hình.
  static func runSingle(method: TypingMethods, context: [String], raw: String) -> Outcome {
    let p = InputProcessor(method: method)
    p.newWord()
    for word in context {
      for ch in word { p.push(char: ch) }
      pressSpace(p)
    }
    _ = EventSimulator.drainRecordedOutputForTests()
    for ch in raw { p.push(char: ch) }
    let rawTyped = p.transformed.precomposedStringWithCanonicalMapping
    let isReal = TypingEnvironment.current.isRealSyllable(rawTyped.lowercased())
    pressSpace(p)
    let output = EventSimulator.drainRecordedOutputForTests()
    return Outcome(
      rawTyped: rawTyped, final: screen(after: output, from: rawTyped), rawTypedIsRealSyllable: isReal)
  }

  /// Ca sửa ngược: từ ngữ cảnh CUỐI là từ trước gõ hỏng; dựng lại cả dòng (theo trục NFC/NFD của
  /// từng lần phát) và trả hai từ cuối.
  static func runRetro(method: TypingMethods, context: [String], raw: String) -> Outcome {
    let p = InputProcessor(method: method)
    p.newWord()
    var screen = ""
    func nfc() -> String { screen.precomposedStringWithCanonicalMapping }
    func apply(_ output: [EventSimulator.RecordedOutput]) {
      for entry in output {
        switch entry {
        case .replacement(let bs, let text, _, let usesNFC):
          if usesNFC {
            var chars = Array(nfc())
            chars.removeLast(min(bs, chars.count))
            screen = (String(chars) + text).decomposedStringWithCanonicalMapping
          } else {
            var scalars = String.UnicodeScalarView(screen.unicodeScalars)
            scalars.removeLast(min(bs, scalars.count))
            screen = (String(scalars) + text).decomposedStringWithCanonicalMapping
          }
        case .backspace(let n):
          var chars = Array(nfc())
          chars.removeLast(min(n, chars.count))
          screen = String(chars).decomposedStringWithCanonicalMapping
        case .optionBackspace:
          var chars = Array(nfc())
          while let last = chars.last, last != " " { chars.removeLast() }
          screen = String(chars).decomposedStringWithCanonicalMapping
        case .string(let text):
          screen += text.decomposedStringWithCanonicalMapping
        }
      }
    }
    var prevTyped = ""
    var prevIsReal = false
    let lastContext = context.count - 1
    for (index, word) in (context + [raw]).enumerated() {
      for ch in word { p.push(char: ch) }
      let typed = p.transformed.precomposedStringWithCanonicalMapping
      if index == lastContext {
        prevTyped = typed
        prevIsReal = TypingEnvironment.current.isRealSyllable(typed.lowercased())
      }
      screen += typed.decomposedStringWithCanonicalMapping
      _ = EventSimulator.drainRecordedOutputForTests()
      let passed = pressSpace(p)
      apply(EventSimulator.drainRecordedOutputForTests())
      if passed { screen += " " }
    }
    let words = nfc().split(separator: " ").map(String.init)
    return Outcome(
      rawTyped: prevTyped, final: words.suffix(2).joined(separator: " "),
      rawTypedIsRealSyllable: prevIsReal)
  }
}
