import CoreGraphics
import Defaults
import XCTest

@testable import vkey

/// Chính sách "Từ lạ" (4 chế độ) — ca 1–11 của kế hoạch, đi qua `InputProcessor`.
///
/// "Từ lạ X" lấy từ danh sách bộ đo (3) (`SyllableMeasurementTests`): gõ Telex chuẩn ra
/// đúng chữ có dấu, không recovery, nhưng không phải âm tiết thật:
///   - `kheemx` → "khễm" (lớp đổi thanh, 0 gợi ý),
///   - `thoangf` → "thoàng" (lớp đổi thanh, 3 gợi ý),
///   - `nhuyeenj` → "nhuyện" (lớp đổi phụ âm đầu, đúng 1 gợi ý "huyện").
/// Kiểm chuỗi hiển thị (`transformed`) và hành động xuống từ (`pendingCommitAction`), không
/// gửi phím thật — trừ ca 10/11 đi trọn `applySpellDecisionAndAdvance`.
final class UnknownSyllablePolicyTests: XCTestCase {
  private var snapshot: DefaultsSnapshot?

  private static let allPolicies = UnknownSyllablePolicy.allCases

  override func setUpWithError() throws {
    try super.setUpWithError()
    AutocorrectDictionary.shared.warmUp()
    snapshot = DefaultsSnapshot(
      .autoTypoCorrection, .newStyleTonePlacement, .freeMarkModeEnabled, .allowedZWJF,
      .spellCheckEnabled, .englishAutoRestoreEnabled, .restorePolicy, .useEnVnReference,
      .suggestionEnabled, .autoApplyHighConfidenceSuggestion, .personalDictionaryEnabled,
      .userAllowWords, .userDenyWords, .userKeepWords, .unknownSyllablePolicy,
      .autoCapitalizeEnabled, .hudEnabled, .macroEnabled)
    Defaults[.autoTypoCorrection] = true
    Defaults[.newStyleTonePlacement] = true
    Defaults[.freeMarkModeEnabled] = false
    Defaults[.allowedZWJF] = Defaults.Keys.allowedZWJF.defaultValue
    Defaults[.spellCheckEnabled] = true
    Defaults[.englishAutoRestoreEnabled] = true
    Defaults[.restorePolicy] = Defaults.Keys.restorePolicy.defaultValue
    Defaults[.useEnVnReference] = Defaults.Keys.useEnVnReference.defaultValue
    Defaults[.suggestionEnabled] = Defaults.Keys.suggestionEnabled.defaultValue
    Defaults[.autoApplyHighConfidenceSuggestion] = Defaults.Keys.autoApplyHighConfidenceSuggestion.defaultValue
    Defaults[.personalDictionaryEnabled] = true
    Defaults[.userAllowWords] = []
    Defaults[.userDenyWords] = []
    Defaults[.userKeepWords] = []
    Defaults[.unknownSyllablePolicy] = .restoreRaw
    Defaults[.autoCapitalizeEnabled] = true
    Defaults[.macroEnabled] = false

    if LexiconManager.shared.syllableIndex().isEmpty {
      LexiconManager.shared.reload()
    }
    guard !LexiconManager.shared.syllableIndex().isEmpty else {
      throw XCTSkip("Chỉ mục âm tiết chưa dựng — mọi chế độ coi như không có từ lạ")
    }
  }

  override func tearDown() {
    snapshot?.restore()
    snapshot = nil
    super.tearDown()
  }

  // MARK: - Helpers

  private func typed(_ keys: String, _ method: TypingMethods = .Telex) -> InputProcessor {
    let p = InputProcessor(method: method)
    p.newWord()
    for c in keys { p.push(char: c) }
    return p
  }

  /// Chuỗi hiển thị sau từng phím.
  private func steps(_ keys: String, _ method: TypingMethods = .Telex) -> [String] {
    let p = InputProcessor(method: method)
    p.newWord()
    return keys.map { c in
      p.push(char: c)
      return p.transformed.precomposedStringWithCanonicalMapping
    }
  }

  private func action(_ p: InputProcessor) -> InputProcessor.CommitAction {
    p.pendingCommitAction()?.action ?? .none
  }

  private func withPolicy(_ policy: UnknownSyllablePolicy, _ body: () throws -> Void) rethrows {
    try withDefault(.unknownSyllablePolicy, policy, run: body)
  }

  private func assertIsUnknownX(
    _ keys: String, _ expected: String, _ method: TypingMethods = .Telex,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    let p = typed(keys, method)
    XCTAssertEqual(p.transformed.precomposedStringWithCanonicalMapping, expected, file: file, line: line)
    XCTAssertFalse(p.stopProcessing, "'\(keys)': validator phải cho qua", file: file, line: line)
    XCTAssertFalse(
      LexiconManager.shared.isRealSyllable(expected), "'\(expected)' phải là từ lạ", file: file, line: line)
  }

  private static let unknownX: [(keys: String, word: String)] = [
    ("kheemx", "khễm"), ("thoangf", "thoàng"), ("nhuyeenj", "nhuyện"),
  ]

  // MARK: - Ca 1: X + Space ở 4 chế độ (Telex)

  func testCase1a_restoreRaw_returnsRawKeys() {
    for (keys, word) in Self.unknownX {
      assertIsUnknownX(keys, word)
      let p = typed(keys)
      guard case .unknownVietnamese = p.pendingCommitAction()?.decision else {
        XCTFail("'\(keys)': phải là .unknownVietnamese"); continue
      }
      XCTAssertEqual(action(p), .restoreRaw(keys), keys)
    }
  }

  func testCase1b_blockWhileTyping_locksAtTheKeyThatLosesThePath() {
    withPolicy(.blockWhileTyping) {
      // "khêm" không còn đường tới âm tiết thật nào → khoá ngay ở `m`.
      XCTAssertEqual(steps("kheemx"), ["k", "kh", "khe", "khê", "kheem", "kheemx"])
      // "thoang" còn đường ("thoáng"); "thoàng" thì không → khoá ở phím thanh.
      XCTAssertEqual(
        steps("thoangf"), ["t", "th", "tho", "thoa", "thoan", "thoang", "thoangf"])
      XCTAssertEqual(steps("nhuyeenj").last, "nhuyeenj")
      let p = typed("thoangf")
      XCTAssertTrue(p.stopProcessing, "khoá như recovery")
      XCTAssertEqual(action(p), .none, "màn hình đã là phím thô")

      // Backspace ngay sau phím bị chặn: về đúng trạng thái trước đó.
      _ = p.pop(usesNFC: true)
      XCTAssertEqual(p.transformed, "thoang")
      XCTAssertFalse(p.stopProcessing)

      // Còn đường (thiếu mũ có thể gõ sau) nên không chặn giữa chừng; xuống từ thì trả thô.
      let deferred = typed("bamx")
      XCTAssertEqual(deferred.transformed.precomposedStringWithCanonicalMapping, "bãm")
      XCTAssertFalse(LexiconManager.shared.isRealSyllable("bãm"))
      XCTAssertEqual(action(deferred), .restoreRaw("bamx"))
    }
  }

  func testCase1b_blockWhileTyping_replayAfterBackspaceMatchesTypingForward() {
    withPolicy(.blockWhileTyping) {
      // `kheemxk` ⌫ → dựng lại `kheemx` qua `reconstructState`: cũng phải bị chặn.
      let p = typed("kheemxk")
      _ = p.pop(usesNFC: true)
      XCTAssertEqual(p.transformed, "kheemx")
      XCTAssertTrue(p.stopProcessing)
    }
  }

  func testCase1c_autoCorrect_onlyWithExactlyOneCandidate() {
    withPolicy(.autoCorrect) {
      let one = typed("nhuyeenj")
      XCTAssertEqual(
        one.pendingCommitAction()?.decision,
        .unknownVietnamese(suggestions: ["huyện"], confident: true))
      XCTAssertEqual(action(one), .replace("huyện"))

      let many = typed("thoangf")
      if case .unknownVietnamese(let s, _)? = many.pendingCommitAction()?.decision {
        XCTAssertGreaterThan(s.count, 1)
      } else {
        XCTFail("'thoangf': phải là .unknownVietnamese")
      }
      XCTAssertEqual(action(many), .restoreRaw("thoangf"))

      let none = typed("kheemx")
      XCTAssertEqual(none.pendingCommitAction()?.decision, .unknownVietnamese(suggestions: []))
      XCTAssertEqual(action(none), .restoreRaw("kheemx"))
    }
  }

  func testCase1c_autoCorrect_keepsCase() {
    withPolicy(.autoCorrect) {
      let p = InputProcessor(method: .Telex)
      p.newWord()
      p.wordBuffer.firstLetterAutoCapitalized = true  // như tự viết hoa đầu câu
      for c in "Nhuyeenj" { p.push(char: c) }
      XCTAssertEqual(action(p), .replace("Huyện"))
    }
  }

  func testCase1d_notifyOnly_keepsWordAndShowsHUDEvenWhenHUDDisabled() {
    Defaults[.hudEnabled] = false
    withPolicy(.notifyOnly) {
      let p = typed("thoangf")
      var notices: [(String, [String])] = []
      p.onUnknownSyllableNotice = { notices.append(($0, $1)) }
      XCTAssertFalse(
        p.applySpellDecisionAndAdvance(endingChar: " ", swallowEndingChar: true),
        "Chỉ báo: giữ chữ, không thay")
      XCTAssertEqual(p.transformed.precomposedStringWithCanonicalMapping, "thoàng")
      XCTAssertEqual(notices.count, 1)
      XCTAssertEqual(notices.first?.0.precomposedStringWithCanonicalMapping, "thoàng")
      XCTAssertFalse(notices.first?.1.isEmpty ?? true)
      XCTAssertLessThanOrEqual(notices.first?.1.count ?? 99, 3)
    }
  }

  // MARK: - Ca 2: từ thường, kể cả kiểu gõ sửa lỗi, không đổi ở cả 4 chế độ

  func testCase2_commonWordsUnchangedInAllModesAndNeverBlockedMidWord() {
    let cases: [(keys: String, word: String, action: InputProcessor.CommitAction)] = [
      ("nguwowif", "người", .none),
      ("tieengs", "tiếng", .none),
      ("tifeen", "tiền", .none),
      ("thfi", "thì", .none),
      ("veit", "viet", .restoreRaw("veit")),  // nhánh tiếng Anh sẵn có, không phải từ lạ
      ("dduwowcj", "được", .none),
    ]
    let baseline = Dictionary(uniqueKeysWithValues: cases.map { ($0.keys, steps($0.keys)) })
    for policy in Self.allPolicies {
      withPolicy(policy) {
        for c in cases {
          XCTAssertEqual(steps(c.keys), baseline[c.keys], "\(policy) \(c.keys): không chặn giữa chừng")
          let p = typed(c.keys)
          XCTAssertEqual(p.transformed.precomposedStringWithCanonicalMapping, c.word, "\(policy) \(c.keys)")
          XCTAssertEqual(action(p), c.action, "\(policy) \(c.keys)")
        }
      }
    }
  }

  // MARK: - Ca 3: kiểu dấu cũ

  func testCase3_oldStyleToneUnchanged() {
    Defaults[.newStyleTonePlacement] = false
    for policy in Self.allPolicies {
      withPolicy(policy) {
        let p = typed("khoer")
        XCTAssertEqual(p.transformed.precomposedStringWithCanonicalMapping, "khỏe", "\(policy)")
        XCTAssertEqual(action(p), .none, "\(policy)")
      }
    }
  }

  // MARK: - Ca 4: chữ hoa đầu do người gõ vs tự viết hoa đầu câu

  func testCase4_userTypedCapitalIsExempt() {
    XCTAssertFalse(LexiconManager.shared.isRealSyllable("krông"))
    for policy in Self.allPolicies {
      withPolicy(policy) {
        let p = typed("Kroong")
        XCTAssertEqual(p.transformed.precomposedStringWithCanonicalMapping, "Krông", "\(policy)")
        XCTAssertEqual(action(p), .none, "\(policy)")
      }
    }
  }

  func testCase4_autoCapitalizedFirstLetterFollowsPolicy() {
    for policy in Self.allPolicies {
      withPolicy(policy) {
        let p = InputProcessor(method: .Telex)
        p.changeActiveApp("com.apple.Notes")
        pressKey(p, Self.keyCode(".")!)
        pressKey(p, 49)  // Space
        for c in "kroong" { pressKey(p, Self.keyCode(c)!) }
        XCTAssertTrue(p.wordBuffer.firstLetterAutoCapitalized, "\(policy)")
        XCTAssertEqual(String(p.keys), "Kroong", "\(policy)")
        switch policy {
        case .restoreRaw:
          XCTAssertEqual(p.transformed.precomposedStringWithCanonicalMapping, "Krông")
          XCTAssertEqual(action(p), .restoreRaw("Kroong"))
        case .blockWhileTyping:
          XCTAssertEqual(p.transformed, "Kroong", "chặn ở `n` (sau `oo` lặp)")
          XCTAssertEqual(action(p), .none)
        case .autoCorrect:
          XCTAssertEqual(p.transformed.precomposedStringWithCanonicalMapping, "Krông")
          XCTAssertEqual(action(p), .replace("Rông"), "đúng một ứng viên (bỏ phím k)")
        case .notifyOnly:
          guard case .notify(let word, _) = action(p) else {
            XCTFail("phải báo HUD"); return
          }
          XCTAssertEqual(word.precomposedStringWithCanonicalMapping, "Krông")
        }
      }
    }
  }

  // MARK: - Ca 5, 6: không nguyên âm, không phải âm tiết sạch

  func testCase5_noVowelWordsUnchanged() {
    let baselineDDG = typed("ddg").transformed
    for policy in Self.allPolicies {
      withPolicy(policy) {
        let ddc = typed("ddc")
        XCTAssertEqual(ddc.transformed, "đc", "\(policy)")
        XCTAssertEqual(action(ddc), .none, "\(policy)")
        let ddg = typed("ddg")
        XCTAssertEqual(ddg.transformed, baselineDDG, "\(policy)")
        XCTAssertEqual(action(ddg), .none, "\(policy)")
      }
    }
  }

  /// 5.2: phần dư chữ lặp do gõ thừa phím được tự sửa về âm tiết thật (`TypoCorrector`) ở
  /// mọi chính sách "Từ lạ"; tắt "Tự áp gợi ý độ tin cậy cao" thì giữ nguyên như cũ.
  func testCase6_repeatedLetterResidueCorrected() {
    for policy in Self.allPolicies {
      withPolicy(policy) {
        let p = typed("chuwaaa")
        XCTAssertEqual(p.transformed.precomposedStringWithCanonicalMapping, "chưaaa", "\(policy)")
        XCTAssertEqual(action(p), .replace("chưa"), "\(policy)")
        withDefault(.autoApplyHighConfidenceSuggestion, false) {
          XCTAssertEqual(action(typed("chuwaaa")), .none, "\(policy) tắt tự áp")
        }
      }
    }
  }

  // MARK: - Ca 7: "Cho phép âm tiết ngoài từ điển" bật

  func testCase7_outOfDictionarySwitchKeepsEverything() {
    Defaults[.freeMarkModeEnabled] = true
    for policy in Self.allPolicies {
      withPolicy(policy) {
        for (keys, word) in [("tauw", "taư"), ("khoee", "khôe")] + Self.unknownX {
          let p = typed(keys)
          XCTAssertEqual(p.transformed.precomposedStringWithCanonicalMapping, word, "\(policy) \(keys)")
          XCTAssertEqual(action(p), .none, "\(policy) \(keys)")
        }
      }
    }
  }

  // MARK: - Ca 8: từ điển cá nhân

  func testCase8_personalAllowWordIsKept() {
    Defaults[.userAllowWords] = ["thoàng"]
    for policy in Self.allPolicies {
      withPolicy(policy) {
        XCTAssertEqual(steps("thoangf").last, "thoàng", "\(policy): không chặn")
        XCTAssertEqual(action(typed("thoangf")), .none, "\(policy)")
      }
    }
  }

  // MARK: - Ca 9: VNI

  func testCase9_vniBehavesLikeTelex() {
    let vniX: [(keys: String, word: String)] = [
      ("khe6m4", "khễm"), ("thoang2", "thoàng"), ("nhuye6n5", "nhuyện"),
    ]
    for (keys, word) in vniX {
      assertIsUnknownX(keys, word, .VNI)
      withPolicy(.restoreRaw) {
        XCTAssertEqual(action(typed(keys, .VNI)), .restoreRaw(keys), keys)
      }
      withPolicy(.blockWhileTyping) {
        XCTAssertEqual(typed(keys, .VNI).transformed, keys, "\(keys): khoá thô ở phím thanh")
      }
      withPolicy(.notifyOnly) {
        guard case .notify(let shown, let suggestions) = action(typed(keys, .VNI)) else {
          XCTFail("\(keys): phải báo HUD"); return
        }
        XCTAssertEqual(shown.precomposedStringWithCanonicalMapping, word)
        XCTAssertLessThanOrEqual(suggestions.count, 3)
      }
    }
    withPolicy(.autoCorrect) {
      XCTAssertEqual(action(typed("nhuye6n5", .VNI)), .replace("huyện"))
      XCTAssertEqual(action(typed("khe6m4", .VNI)), .restoreRaw("khe6m4"))
    }
  }

  // MARK: - Ca 10: giãn nhịp HUD

  func testCase10_threeUnknownWordsWithinTwoSecondsShowHUDOnce() {
    withPolicy(.notifyOnly) {
      let p = InputProcessor(method: .Telex)
      var now = Date(timeIntervalSinceReferenceDate: 1_000)
      p.noticeClock = { now }
      var notices: [String] = []
      p.onUnknownSyllableNotice = { word, _ in notices.append(word) }

      let started = Date()
      for (offset, (keys, _)) in zip([0.0, 0.7, 1.9], Self.unknownX) {
        now = Date(timeIntervalSinceReferenceDate: 1_000 + offset)
        p.newWord()
        for c in keys { p.push(char: c) }
        XCTAssertFalse(p.applySpellDecisionAndAdvance(endingChar: " ", swallowEndingChar: true))
      }
      XCTAssertLessThan(Date().timeIntervalSince(started), 0.5, "không trễ phím")
      XCTAssertEqual(notices.count, 1, "3 từ lạ trong 2 s → HUD một lần")

      now = Date(timeIntervalSinceReferenceDate: 1_000 + 2.1)
      p.newWord()
      for c in "kheemx" { p.push(char: c) }
      p.applySpellDecisionAndAdvance(endingChar: " ", swallowEndingChar: true)
      XCTAssertEqual(notices.count, 2, "quá 2 s → báo lại")
    }
  }

  // MARK: - Ca 11: tự sửa rồi Backspace

  func testCase11_autoCorrectSingleCandidateThenBackspace() {
    withPolicy(.autoCorrect) {
      let p = typed("nguwowifi")
      XCTAssertEqual(p.transformed.precomposedStringWithCanonicalMapping, "ngườii")
      XCTAssertEqual(action(p), .replace("người"))
      XCTAssertTrue(p.applySpellDecisionAndAdvance(endingChar: " ", swallowEndingChar: true))
      XCTAssertNil(p.previousWordState, "không giữ 'ngườii' để Backspace dựng lại")
      let (backspaces, diff) = p.pop(usesNFC: true)
      XCTAssertEqual(backspaces, 0, "OS tự xoá dấu cách")
      XCTAssertTrue(diff.isEmpty)
      XCTAssertEqual(p.transformed, "")
      XCTAssertTrue(p.wordState.isBlank)
    }
  }

  // MARK: - Event helpers

  private static func keyCode(_ char: Character) -> UInt16? {
    let layout = KeyboardUS()
    for code in 0..<128 where layout.mapText(keyCode: Int64(code), withShift: false) == char {
      return UInt16(code)
    }
    return nil
  }

  private func pressKey(_ p: InputProcessor, _ code: UInt16) {
    let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: true)!
    event.flags = []
    _ = p.handleEvent(event: event)
  }
}
