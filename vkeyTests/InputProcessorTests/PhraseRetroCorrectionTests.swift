import Defaults
import XCTest

@testable import VKeyCore
@testable import vkey

/// Sửa ngược từ trước theo cụm: từ trước không có thật, từ vừa gõ làm rõ cụm → thay cả
/// "trước␣nay"; ⌫ ngay sau trả lại cả hai từ như đã gõ.
final class PhraseRetroCorrectionTests: SpellResetTestCase {
  private var snapshot: DefaultsSnapshot?

  override func setUp() {
    super.setUp()
    snapshot = DefaultsSnapshot(
      .typoCorrectionExceptions, .typoUndoOnce, .autoTypoCorrection, .autoApplyHighConfidenceSuggestion,
      .statisticsEnabled, .phraseRetroCorrection, .adjacentKeyCorrection, .macroEnabled,
      .newStyleTonePlacement, .freeMarkModeEnabled, .allowedZWJF, .autoCapitalizeEnabled)
    Defaults[.typoCorrectionExceptions] = []
    Defaults[.typoUndoOnce] = []
    Defaults.reset(.autoTypoCorrection)
    Defaults.reset(.phraseRetroCorrection)
    Defaults.reset(.adjacentKeyCorrection)
    Defaults.reset(.newStyleTonePlacement)
    Defaults.reset(.freeMarkModeEnabled)
    Defaults.reset(.allowedZWJF)
    Defaults[.autoCapitalizeEnabled] = false
    Defaults[.statisticsEnabled] = false
    Defaults[.macroEnabled] = false
    _ = EventSimulator.drainRecordedOutputForTests()
  }

  override func tearDown() {
    _ = EventSimulator.drainRecordedOutputForTests()
    snapshot?.restore()
    super.tearDown()
  }

  // MARK: - Harness

  private static let spaceKey: UInt16 = 49
  private static let deleteKey: UInt16 = 51

  /// Gõ từng từ (phím thô) kết bằng Space thật, dựng lại "màn hình" từ các lần phát phím đã
  /// ghi, theo đúng trục NFC/NFD của lần phát.
  private final class Line {
    let p: InputProcessor
    private(set) var screen = ""  // NFD — so sánh qua `text`

    init(_ method: TypingMethods = .Telex, nfc: Bool = false, app: String = "") {
      p = InputProcessor(method: method)
      p.activeApp = app
      p.focusedFieldKind = nfc ? .nativePanel : .unknown
      p.newWord()
    }

    var text: String { screen.precomposedStringWithCanonicalMapping }

    @discardableResult
    func press(_ code: UInt16) -> Bool {
      let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: true)!
      event.flags = []
      let passed = p.handleEvent(event: event) != nil
      apply(EventSimulator.drainRecordedOutputForTests())
      return passed
    }

    func type(_ words: String) {
      for word in words.split(separator: " ") {
        for c in word { p.push(char: c) }
        screen += p.transformed.decomposedStringWithCanonicalMapping
        _ = EventSimulator.drainRecordedOutputForTests()
        space()
      }
    }

    /// Space thật; đi tiếp tới app thì thêm dấu cách vào màn hình.
    func space() {
      if press(PhraseRetroCorrectionTests.spaceKey) { screen += " " }
    }

    func backspace() {
      if press(PhraseRetroCorrectionTests.deleteKey) {
        // ⌫ đi tiếp tới app: xoá một ký tự thật.
        var chars = Array(text)
        if !chars.isEmpty { chars.removeLast() }
        screen = String(chars).decomposedStringWithCanonicalMapping
      }
    }

    private func apply(_ output: [EventSimulator.RecordedOutput]) {
      for entry in output {
        switch entry {
        case .replacement(let bs, let s, _, let nfc):
          if nfc {
            var chars = Array(text)
            chars.removeLast(min(bs, chars.count))
            screen = (String(chars) + s).decomposedStringWithCanonicalMapping
          } else {
            var scalars = Array(screen.unicodeScalars)
            scalars.removeLast(min(bs, scalars.count))
            var view = String.UnicodeScalarView()
            view.append(contentsOf: scalars)
            screen = (String(view) + s).decomposedStringWithCanonicalMapping
          }
        case .backspace(let n):
          var chars = Array(text)
          chars.removeLast(min(n, chars.count))
          screen = String(chars).decomposedStringWithCanonicalMapping
        case .optionBackspace:
          // ⌥⌫ xoá một từ (tới dấu cách trước).
          var chars = Array(text)
          while let last = chars.last, last != " " { chars.removeLast() }
          screen = String(chars).decomposedStringWithCanonicalMapping
        case .string(let s):
          screen += s.decomposedStringWithCanonicalMapping
        }
      }
    }
  }

  // MARK: - Sửa ngược

  func testRetroCorrectsBrokenPreviousWordTelexNFD() {
    let line = Line()
    line.type("lmaf")
    XCTAssertEqual(line.text, "lmaf ", "từ trước gõ hỏng: trả phím thô")
    XCTAssertEqual(line.p.leftContext.previous?.rawKeys, "lmaf")
    line.type("vieecj")
    XCTAssertEqual(line.text, "làm việc ")
    XCTAssertEqual(line.p.leftContext.words, ["làm", "việc"], "ngữ cảnh mang chữ đã sửa")
    XCTAssertNil(line.p.leftContext.previous)
  }

  func testRetroCorrectsBrokenPreviousWordTelexNFC() {
    let line = Line(nfc: true, app: "com.apple.TextEdit")
    line.type("thnahf phoos")
    XCTAssertEqual(line.text, "thành phố ")
  }

  func testRetroCorrectsBrokenPreviousWordVNI() {
    let line = Line(.VNI)
    line.type("lma2 vie65c")
    XCTAssertEqual(line.text, "làm việc ")
    let nfc = Line(.VNI, nfc: true)
    nfc.type("thnah2 pho61")
    XCTAssertEqual(nfc.text, "thành phố ")
  }

  /// Từ trước vkey đã tự sửa vội ("taa" → "ta", bỏ một a) được xét lại khi từ sau làm rõ cụm:
  /// "tâm thần" (thiếu chữ m) thắng "ta thần". (Trước GĐ9 ví dụ là `daa` + `toocj`; nay `daa`
  /// đầu câu để nguyên vì "dân" phổ biến hơn hẳn "da", `CommitPolicy.resolvingHalfFix`.)
  func testRetroRevisesPrematurelyAutocorrectedPreviousWord() {
    let line = Line()
    line.type("taa")
    XCTAssertEqual(line.text, "ta ", "chưa có ngữ cảnh: bỏ nửa cặp dấu mũ")
    XCTAssertEqual(line.p.leftContext.previous?.autoCorrected, true)
    line.type("thaanf")
    XCTAssertEqual(line.text, "tâm thần ")
    XCTAssertEqual(line.p.leftContext.words, ["tâm", "thần"])
    // Bỏ dở lúc xuống từ (`daa`: "da" hay "dân") thì từ sau vẫn sửa ngược được.
    let abstained = Line()
    abstained.type("daa")
    XCTAssertEqual(abstained.text, "daa ")
    abstained.type("toocj")
    XCTAssertEqual(abstained.text, "dân tộc ")
  }

  /// Chính tả phụ âm đầu bỏ dở vì phím kề cho chữ hợp ngữ cảnh hơn (`kamf`: "càm" / "làm",
  /// GĐ12): chữ thô để nguyên, từ sau sửa ngược.
  func testRetroFixesInitialSpellingLeftAsTyped() {
    let line = Line()
    line.type("thoj kamf")
    XCTAssertEqual(line.text, "thọ kamf ", "không sửa thành \"càm\"")
    line.type("owr")
    XCTAssertEqual(line.text, "thọ làm ở ")
  }

  /// Chữ vkey tự sửa ra trùng từ tiếng Anh ("mann" → "man") vẫn được xét lại: người gõ không
  /// gõ chữ tiếng Anh. (`mayy` đầu câu nay để nguyên vì "máy" phổ biến hơn "may", GĐ9.)
  func testRetroRevisesAutocorrectionThatHappensToBeEnglish() {
    let line = Line()
    line.type("mann")
    XCTAssertEqual(line.text, "man ")
    line.type("hinhf")
    XCTAssertEqual(line.text, "màn hình ")
    let abstained = Line()
    abstained.type("mayy bay")
    XCTAssertEqual(abstained.text, "máy bay ")
    // Chữ tiếng Anh người dùng tự gõ thì không sửa ngược.
    let typed = Line()
    typed.type("may bay")
    XCTAssertEqual(typed.text, "may bay ")
  }

  /// Phím huỷ dấu thừa mà tự sửa bỏ dở (`hieeen`: "hiên" hay "hiền" chưa rõ) giữ chữ thô, rồi từ
  /// sau làm rõ cụm ("hiền thục"): vẫn được sửa ngược như từ gõ hỏng khác.
  func testRetroCompletesAbandonedCancelResidue() {
    let line = Line()
    line.type("coo hieeen")
    XCTAssertEqual(line.text, "cô hieen ", "chưa rõ: không sửa một nửa")
    line.type("thucj")
    XCTAssertEqual(line.text, "cô hiền thục ")
    // Sau "ông", "hiện" là kết hợp quen trên Wikipedia ("ông hiện là…") và hợp ngữ cảnh hơn hẳn
    // mọi cách đọc khác (GĐ9): sửa luôn lúc xuống từ; từ sau vẫn làm rõ "hiền thục".
    let collocation = Line()
    collocation.type("vowj oong hieeen")
    XCTAssertEqual(collocation.text, "vợ ông hiện ")
    collocation.type("thucj")
    XCTAssertEqual(collocation.text, "vợ ông hiền thục ")
  }

  func testBackspaceAfterRetroOfAutocorrectedWordUndoesOneStep() {
    let line = Line()
    line.type("taa thaanf")
    XCTAssertEqual(line.text, "tâm thần ")
    line.backspace()
    XCTAssertEqual(line.text, "ta thần", "lùi đúng một bước: về màn hình trước lần sửa ngược")
    // Chỉ từ chối bước sửa ngược: "taa" (vkey đã sửa thành "ta") không vào danh sách hoàn tác,
    // hoàn tác lần hai cũng không làm mất lần sửa đầu.
    line.space()
    XCTAssertEqual(Defaults[.typoUndoOnce], [])
    let again = Line()
    again.type("taa thaanf")
    again.backspace()
    again.space()
    XCTAssertEqual(Defaults[.typoCorrectionExceptions], [])
    let alone = Line()
    alone.type("taa")
    XCTAssertEqual(alone.text, "ta ")
  }

  func testRetroKeepsEarlierContext() {
    let line = Line()
    line.type("tooi lmaf vieecj")
    XCTAssertEqual(line.text, "tôi làm việc ")
    XCTAssertEqual(line.p.leftContext.words, ["tôi", "làm", "việc"])
  }

  func testRetroCombinesWithCorrectionOfCurrentWord() {
    let line = Line()
    line.type("thnahf phooos")
    XCTAssertEqual(line.text, "thành phố ")
    XCTAssertEqual(line.p.typoUndo.pending?.previous?.rawKeys, "thnahf")
    XCTAssertEqual(line.p.typoUndo.pending?.currentCorrected, true)
  }

  // MARK: - ⌫ hoàn tác

  func testBackspaceRightAfterRetroRestoresBothWords() {
    let line = Line()
    line.type("lmaf vieecj")
    XCTAssertEqual(line.text, "làm việc ")
    line.backspace()
    XCTAssertEqual(line.text, "lmaf việc", "trả lại cả hai từ như đã gõ, bỏ dấu cách")
    XCTAssertEqual(String(line.p.keys), "vieecj", "từ sau thành từ đang sửa")
    XCTAssertTrue(line.p.typoUndo.suppressed)
    XCTAssertEqual(Defaults[.typoUndoOnce], [], "chưa chốt hai từ vừa trả lại: chưa ghi gì")
    XCTAssertNil(line.p.leftContext.previous, "ngữ cảnh đã cắt: Space không sửa ngược lại")
    line.space()
    XCTAssertEqual(line.text, "lmaf việc ")
    XCTAssertEqual(Defaults[.typoUndoOnce], ["lmaf"], "chỉ ghi từ đã bị sửa")
    XCTAssertEqual(Defaults[.typoCorrectionExceptions], [], "một lần ⌫ chưa cấm sửa")
  }

  func testBackspaceAfterRetroThenDeletingRecordsNothing() {
    // Sửa ngược 2 từ cùng nguyên tắc: ⌫ hoàn tác rồi ⌫ tiếp xoá vào chữ → không ghi gì.
    let line = Line()
    line.type("thnahf phooos")
    line.backspace()
    line.backspace()
    XCTAssertNil(line.p.typoUndo.pendingRejection)
    line.space()
    XCTAssertEqual(Defaults[.typoUndoOnce], [])
    XCTAssertEqual(Defaults[.typoCorrectionExceptions], [])
  }

  func testBackspaceAfterRetroWithCorrectedCurrentRemembersBoth() {
    let line = Line()
    line.type("thnahf phooos")
    line.backspace()
    XCTAssertEqual(line.text, "thnahf " + telex("phooos").precomposedStringWithCanonicalMapping)
    line.space()
    XCTAssertEqual(Set(Defaults[.typoUndoOnce]), ["thnahf", "phooos"])
    XCTAssertEqual(Defaults[.typoCorrectionExceptions], [])
    // Hoàn tác cùng cặp lần thứ hai mới vào "Chữ không tự sửa".
    let second = Line()
    second.type("thnahf phooos")
    second.backspace()
    second.space()
    XCTAssertEqual(Set(Defaults[.typoCorrectionExceptions]), ["thnahf", "phooos"])
    // Gõ lại đúng cặp đó: không sửa ngược nữa.
    let again = Line()
    again.type("thnahf phoos")
    XCTAssertEqual(again.text, "thnahf phố ")
  }

  // MARK: - Không sửa ngược

  func testNoRetroWhenSwitchOff() {
    Defaults[.phraseRetroCorrection] = false
    let line = Line()
    line.type("lmaf vieecj")
    XCTAssertEqual(line.text, "lmaf việc ")
  }

  func testNoRetroWhenAutoApplyOff() {
    Defaults[.autoApplyHighConfidenceSuggestion] = false
    let line = Line()
    line.type("lmaf vieecj")
    XCTAssertEqual(line.text, "lmaf việc ")
  }

  func testNoRetroInTerminalOrAXDirectApps() {
    for app in ["com.apple.Terminal", "com.googlecode.iterm2", "com.apple.Spotlight"] {
      let line = Line(app: app)
      line.type("lmaf vieecj")
      XCTAssertFalse(line.text.hasPrefix("làm"), app)
    }
  }

  func testNoRetroAfterContextCut() {
    // Click chuột / đổi app / phím di chuyển đều đi qua `newWord()`.
    let line = Line()
    line.type("lmaf")
    line.p.newWord()
    line.type("vieecj")
    XCTAssertEqual(line.text, "lmaf việc ")

    // Hai dấu cách liền.
    let spaced = Line()
    spaced.type("lmaf")
    spaced.space()
    spaced.type("vieecj")
    XCTAssertFalse(spaced.text.hasPrefix("làm"))

    // ⌫ lùi qua ranh giới từ.
    let back = Line()
    back.type("lmaf")
    back.backspace()
    XCTAssertNil(back.p.leftContext.previous)
  }

  func testNoRetroWhenAppChangedBetweenWords() {
    let line = Line(app: "com.apple.TextEdit")
    line.type("lmaf")
    line.p.changeActiveApp("com.apple.Notes")
    line.type("vieecj")
    XCTAssertEqual(line.text, "lmaf việc ")
  }

  func testNoRetroForUserCapitalizedPreviousWord() {
    let line = Line()
    line.type("Lmaf vieecj")
    XCTAssertEqual(line.text, "Lmaf việc ", "chữ hoa đầu do người gõ: có thể là tên riêng")
  }

  func testNoRetroWhenPreviousIsRealWord() {
    let line = Line()
    line.type("lam vieecj")
    XCTAssertEqual(line.text, "lam việc ", "từ trước có thật: không bao giờ sửa ngược")
  }

  func testNoRetroWhenNextWordIsNotVietnamese() {
    let line = Line()
    line.type("lmaf github")
    XCTAssertEqual(line.text, "lmaf github ")
  }

  func testNoRetroForPreviousWordInExceptions() {
    Defaults[.typoCorrectionExceptions] = ["lmaf"]
    let line = Line()
    line.type("lmaf vieecj")
    XCTAssertEqual(line.text, "lmaf việc ")
  }

  func testNoRetroWithoutPhraseEvidence() {
    let line = Line()
    line.type("bna ghees")
    XCTAssertEqual(line.text, "bna ghế ", "không ứng viên nào chắc chắn cùng cụm với từ sau")
  }

  /// Chữ đầu câu gõ hỏng, sửa phỏng đoán không có đối thủ: sửa ngược khi gõ từ sau dù hai từ
  /// không thành cụm (`CommitPolicy.uncontestedGuess`).
  func testRetroAppliesUncontestedGuessAtSentenceStart() {
    let line = Line()
    line.type("molwis")
    XCTAssertEqual(line.text, "molwis ", "đầu câu: chưa đoán")
    line.type("veef")
    XCTAssertEqual(line.text, "mới về ")
  }


  // MARK: - Lỗi kép (GĐ11)

  /// Chữ vkey đã tự sửa lúc xuống từ mà hợp ngữ cảnh hai bên hơn hẳn cách sửa ngược thì giữ: cụm
  /// từ điển "vua tôi" không thắng kết hợp quen "của tôi" (`TypoCorrector.retroKeepCorrectionBits`;
  /// ca câu thật, trước GĐ11 thành "vua tôi", "cho được", "chuyển nhà").
  func testRetroKeepsBetterFittingAutoCorrection() {
    for (method, words, expected) in [
      (TypingMethods.Telex, "soos cuua tooi", "số của tôi "),
      (.Telex, "ai bieets chuyeeen nhaf", "ai biết chuyện nhà "),
      (.VNI, "the61 nhu7ng chhi d9u7o7c5", "thế nhưng chỉ được "),
    ] {
      let line = Line(method)
      line.type(words)
      XCTAssertEqual(line.text, expected, words)
    }
  }

  /// Lúc xuống từ vkey chỉ sửa được một nửa lỗi kép (bỏ phím lặp: `xaa` → "xa"); từ sau cho thấy
  /// bản thêm dấu hợp ngữ cảnh hai bên hơn hẳn: sửa ngược dù không thành cụm từ điển
  /// (`TypoCorrector.retroHalfFixUpgradeBits`; ca câu thật).
  func testRetroUpgradesHalfFixedDoubleTypo() {
    let line = Line()
    line.type("quan heej xaa")
    XCTAssertEqual(line.text, "quan hệ xa ", "lúc xuống từ: sửa một nửa")
    line.type("hooij")
    XCTAssertEqual(line.text, "quan hệ xã hội ")
    for (method, words, expected) in [
      (TypingMethods.Telex, "thanhf ngheef quua laf", "thành nghề quả là "),
      (.Telex, "nhuwnng tay", "những tay "),
      (.VNI, "baa noi1", "bà nói "),
    ] {
      let l = Line(method)
      l.type(words)
      XCTAssertEqual(l.text, expected, words)
    }
  }

  // MARK: - Cụm từ điển thua ứng viên gắn hai bên hơn (GĐ13)

  /// Sửa ngược trên chữ thô chọn được cụm từ điển, nhưng một ứng viên khác hợp ngữ cảnh hai bên hơn
  /// hẳn nhờ gắn với chính hai từ bên cạnh: lấy ứng viên đó (`TypoCorrector.retroRivalBits`; ca câu
  /// thật, trước GĐ13 thành "con người", "cao thành", "coi được", "bét ra", "nao nức").
  func testRetroPrefersRivalThatFitsBothNeighbours() {
    for (method, words, expected) in [
      (TypingMethods.Telex, "laay beenhj coh nguwowif", "lây bệnh cho người "),
      (.Telex, "nhooif ddaapj vaoo thanhf", "nhồi đập vào thành "),
      (.Telex, "sau ddos fooi dduwowcj", "sau đó tôi được "),
      (.Telex, "nhuwng laays bts ra", "nhưng lấy bút ra "),
      (.VNI, "naao nu7c1", "náo nức "),
    ] {
      let line = Line(method)
      line.type(words)
      XCTAssertEqual(line.text, expected, words)
    }
  }

  /// Ứng viên chỉ hơn nhờ phổ biến, không gắn với hai bên hơn, không đè cụm đúng
  /// (`TypoCorrector.retroRivalPairBits`): "cái gì" không thành "có gì".
  func testRetroKeepsPhraseAgainstMerelyCommonerRival() {
    let line = Line()
    line.type("khoong conf cis gif")
    XCTAssertEqual(line.text, "không còn cái gì ")
  }

  // MARK: - Xét lại chữ đã tự sửa khi có từ sau (GĐ14)

  /// Chữ vkey đã tự sửa lúc xuống từ mà một ứng viên khác, có từ sau, hợp ngữ cảnh hai bên hơn hẳn:
  /// sửa ngược thay, dù không thành cụm (`TypoCorrector.retroRecheckBits`; ca câu thật, trước GĐ14
  /// thành "lại suất", "kể thúc", "nổi sao", "xe đi", "xã nói").
  func testRetroReplacesAutoCorrectionThatFitsWorse() {
    for (method, words, expected) in [
      (TypingMethods.Telex, "ddoongf vowis laixx suaats", "đồng với lãi suất "),
      (.Telex, "awn chuwa kkeet thucs", "ăn chưa kết thúc "),
      (.Telex, "xawm hinhf ntooi sao", "xăm hình ngôi sao "),
      (.Telex, "thif con sse ddi", "thì con sẽ đi "),
      (.VNI, "va6y5 o6ng daa4 noi1", "vậy ông đã nói "),
    ] {
      let line = Line(method)
      line.type(words)
      XCTAssertEqual(line.text, expected, words)
    }
  }

  /// Bỏ phím lặp lúc xuống từ không bị đổi sang một sửa phải thêm bước nữa (`repeatPlus`), dù sửa đó
  /// hợp hai bên hơn: "cho trả" không thành "chi trả".
  func testRetroKeepsRepeatedKeyFixAgainstLongerRepair() {
    let line = Line()
    line.type("chaaps nhaanj chho trar")
    XCTAssertEqual(line.text, "chấp nhận cho trả ")
  }

  // MARK: - Chữ đã tự sửa thua hẳn về độ gắn hai bên (GĐ15)

  /// Ứng viên chỉ hơn chữ đã tự sửa ít (`TypoCorrector.retroRecheckLowBits`) nhưng gắn với hai từ
  /// bên cạnh hơn hẳn (`retroRecheckPairBits`): sửa ngược thay (ca câu thật, trước GĐ15 thành
  /// "có không", "là cách", "kết thì", "con hiện").
  func testRetroReplacesAutoCorrectionThatFitsNeighboursMuchWorse() {
    for (words, expected) in [
      ("mowis bieets dddos khoong", "mới biết đó không "),
      ("aays ddax lamff cachs", "ấy đã làm cách "),
      ("con ddax ceets thif", "con đã chết thì "),
      ("ccon hieenj", "còn hiện "),
    ] {
      let line = Line()
      line.type(words)
      XCTAssertEqual(line.text, expected, words)
    }
  }

  /// Bỏ dấu đôi không bị đổi sang một sửa thêm bước (`repeatPlus`), dù ứng viên kia gắn hai bên
  /// hơn: "sao ông" không thành "sai ông".
  func testRetroRecheckKeepsDoubledMarkFix() {
    let line = Line()
    line.type("hocj neen saao oong")
    XCTAssertEqual(line.text, "học nên sao ông ")
  }

  // MARK: - Gõ lặp phím + sót chữ (GĐ16)

  /// Lỗi kép "gõ lặp một phím + sót một chữ" (`KeySpaceCorrector.Edit.repeatInsert`): trước GĐ16
  /// đáp án không có trong ứng viên ("pong toả", "tti chờ", "qann tâm", "rong sáng").
  func testRepeatedKeyPlusMissingLetter() {
    for (words, expected) in [
      ("bij ppong toar", "bị phong toả "),
      ("maf cuoocj tti chowf", "mà cuộc thi chờ "),
      ("thif khoong qann taam", "thì không quan tâm "),
      ("rongg sangs", "trong sáng "),
    ] {
      let line = Line()
      line.type(words)
      XCTAssertEqual(line.text, expected, words)
    }
  }

  /// Ứng viên "gõ lặp + sót chữ" không có bằng chứng ngữ cảnh không làm bản sửa khác bớt chắc:
  /// `cuss` vẫn thành "cứ", `onng` + `vuwaf` vẫn "ông vừa".
  func testRepeatInsertRivalWithoutEvidenceDoesNotBlock() {
    for (words, expected) in [
      ("oong baf thif cuss", "ông bà thì cứ "),
      ("vowj nois onng vuwaf", "vợ nói ông vừa "),
    ] {
      let line = Line()
      line.type(words)
      XCTAssertEqual(line.text, expected, words)
    }
  }

  // MARK: - Gõ lặp phím mà quên dấu / sót chữ, đường xuôi (GĐ17)

  /// Bỏ phím lặp ra một chữ khớp cụm ("gia đinh", "địa chi", "biên phong") mà bản thêm dấu của đúng
  /// chữ đó có cụm mạnh hơn hẳn: lấy bản thêm dấu (`CommitPolicy.promotingMarkedOverPhraseRepeat`).
  func testPhraseFormingRepeatFixGivesWayToMarkedPhrase() {
    for (words, expected) in [
      ("trong gia ddinnh", "trong gia đình "),
      ("sao ddiaj chhi", "sao địa chỉ "),
      ("booj ddooij bieen phonng", "bộ đội biên phòng "),
    ] {
      let line = Line()
      line.type(words)
      XCTAssertEqual(line.text, expected, words)
    }
  }

  /// Bỏ phím lặp không bằng chứng ("qua", "danh", "nha") mà cách đọc "gõ lặp + sót chữ" có cụm hợp
  /// ngữ cảnh hơn rất nhiều: lấy nó (`TypoCorrector.repeatInsertRivalPromoteBits`).
  func testRepeatFixGivesWayToFarBetterRepeatInsert() {
    for (words, expected) in [
      ("hangf quans kinh dannh", "hàng quán kinh doanh "),
      ("chuyeen nganhf khacs nhha", "chuyên ngành khác nhau "),
      ("trong khoangr thowif ggia", "trong khoảng thời gian "),
    ] {
      let line = Line()
      line.type(words)
      XCTAssertEqual(line.text, expected, words)
    }
  }

  /// Gõ lặp thuần vẫn chỉ bỏ phím lặp khi cách đọc "gõ lặp + sót chữ" chỉ hơn ít ("có tà", không
  /// thành "có tài"; "thợ ăn", không thành "thợ săn"), và bỏ phím lặp khớp cụm không có bản thêm dấu
  /// mạnh hơn thì giữ ("học sinh").
  func testPureRepeatStaysWhenRepeatInsertOnlySlightlyBetter() {
    for (words, expected) in [
      ("duf khoong cos ttaf", "dù không có tà "),
      ("cho thowj awwn no", "cho thợ ăn no "),
      ("hocj sinhh", "học sinh "),
    ] {
      let line = Line()
      line.type(words)
      XCTAssertEqual(line.text, expected, words)
    }
  }

  // MARK: - Sửa ngược lỗi kép (GĐ18)

  /// Lúc xuống từ vkey chỉ bỏ phím lặp / nửa cặp dấu mũ (`hhi` → "hi", `gaa` → "ga"); có từ sau,
  /// cách đọc "gõ lặp + sót chữ" hợp ngữ cảnh hai bên hơn rất nhiều: sửa ngược thay
  /// (`TypoCorrector.retroRepeatInsertBits`; ca câu thật, trước GĐ18 thành "hi năm", "rong một",
  /// "ga đình", "ung quanh").
  func testRetroReplacesRepeatFixWithFarBetterRepeatInsert() {
    for (method, words, expected) in [
      (TypingMethods.Telex, "hown hhi nawm", "hơn hai năm "),
      (.Telex, "tuooir trer ronng mootj", "tuổi trẻ trong một "),
      (.Telex, "gaa ddinhf", "gia đình "),
      (.Telex, "khacs nhau uung quanh", "khác nhau xung quanh "),
      (.VNI, "xua6t1 kha6u3 llo d9o6ng5", "xuất khẩu lao động "),
    ] {
      let line = Line(method)
      line.type(words)
      XCTAssertEqual(line.text, expected, words)
    }
  }

  /// Bỏ phím lặp vẫn giữ khi cách đọc "gõ lặp + sót chữ" chỉ hơn ít ("cô nào", không thành "con
  /// nào"; "cút khỏi", không thành "chút khỏi").
  func testRetroKeepsRepeatFixAgainstSlightlyBetterRepeatInsert() {
    for (words, expected) in [
      ("nhanh vaf cooo naof", "nhanh và cô nào "),
      ("mayf phair cutts khoir", "mày phải cút khỏi "),
    ] {
      let line = Line()
      line.type(words)
      XCTAssertEqual(line.text, expected, words)
    }
  }

  /// Chữ vkey đã sửa trọn lúc xuống từ (không chỉ bỏ phím lặp) hợp ngữ cảnh hai bên hơn cụm từ điển
  /// của sửa ngược, dù hơn ít: giữ (`TypoCorrector.retroKeepFullCorrectionBits`; ca câu thật, trước
  /// GĐ18 thành "cha mình", "cha cô", "hay không").
  func testRetroKeepsFullAutoCorrectionThatFitsSlightlyBetter() {
    for (words, expected) in [
      ("bans voons cuaa minhf", "bán vốn của mình "),
      ("coong suwcs ccua coo", "công sức của cô "),
      ("thif oong nayy khoong", "thì ông này không "),
    ] {
      let line = Line()
      line.type(words)
      XCTAssertEqual(line.text, expected, words)
    }
  }

  // MARK: - Đảo hai phím liền nhau (GĐ19)

  /// Đảo hai phím liền nhau không có bằng chứng ngữ cảnh vẫn được tự sửa khi hơn hạng nhì chỉ một
  /// chút: hạng nhì thường là chữ bỏ phím đầu, hiếm hơn hẳn ("ám", "ào", "ôi") (`TypoCorrector.uncontestedSwapGap`;
  /// ca câu thật, trước GĐ19 giữ nguyên phím thô). Cả đường xuôi lẫn sửa ngược khi có từ sau.
  func testSwapGuessAppliesWithSmallLead() {
    for (method, words, expected) in [
      (TypingMethods.Telex, "maats atats", "mất tất "),
      (.Telex, "dduwas anof", "đứa nào "),
      (.Telex, "khi otoi", "khi tôi "),
      (.VNI, "to6i lie6n tuc5 l6en", "tôi liên tục lên "),
      (.Telex, "laij gawpj ireeng thu", "lại gặp riêng thu "),
      (.Telex, "nhuwngx lucs wor nhaf", "những lúc ở nhà "),
    ] {
      let line = Line(method)
      line.type(words)
      XCTAssertEqual(line.text, expected, words)
    }
  }

  /// Cách biệt đảo phím không hạ về 0: đảo phím sát nút một cách đọc khác thì vẫn giữ phím thô
  /// (nấc 0 đổi `nya2` thành "này", `bwats` thành "bắt" — đáp án "nhà", "bất").
  func testSwapGuessNeedsSomeLead() {
    for (method, words, expected) in [
      (TypingMethods.VNI, "vu7t1 rac1 kha8p1 nya2", "vứt rác khắp nya2 "),
      (.Telex, "khoong nawmf trong bwats", "không nằm trong bwats "),
    ] {
      let line = Line(method)
      line.type(words)
      XCTAssertEqual(line.text, expected, words)
    }
  }

  // MARK: - Chèn phím, hạ cách biệt, chặn đổi thanh đã gõ (GĐ20)

  /// Chèn phím dấu / phím kề / chèn chữ không có bằng chứng ngữ cảnh được tự áp khi hơn hạng nhì
  /// 0,75 điểm (`TypoCorrector.uncontestedInsertGap`; ca câu thật, trước GĐ20 giữ phím thô).
  func testInsertGuessAppliesWithSmallerLead() {
    for (method, words, expected) in [
      (TypingMethods.Telex, "ddinhf thoj laij trioi", "đình thọ lại trôi "),
      (.Telex, "cos ddawcj quyeenf ddawc", "có đặc quyền đặc "),
      (.Telex, "oong chuwowng keerd", "ông chương kể "),
      (.VNI, "to6i lie6n tuc5 l6n", "tôi liên tục lên "),
      (.Telex, "thowr daif rookf aam", "thở dài rồi âm "),
    ] {
      let line = Line(method)
      line.type(words)
      XCTAssertEqual(line.text, expected, words)
    }
  }

  /// Chữ sửa đổi mất thanh người gõ đã gõ (`lams` "lám" → "làm" bằng chèn phím `f`; đáp án "lắm")
  /// vẫn cần cách biệt cũ (`TypoCorrector.uncontestedToneChangeGap`): giữ phím thô.
  func testInsertGuessKeepsTypedTone() {
    for (method, words, expected) in [
      (TypingMethods.Telex, "kinh haix lams", "kinh hãi lams "),
      (.VNI, "d9au lam1", "đau lam1 "),
    ] {
      let line = Line(method)
      line.type(words)
      XCTAssertEqual(line.text, expected, words)
    }
  }

  // MARK: - Gõ lặp phím kèm quên dấu, mọi vị trí; phím thừa kề phím dấu (GĐ21)

  /// Lỗi kép gõ lặp phím mà bước hai chỉ thêm dấu vào chữ bỏ phím lặp được tự áp như sửa không đối
  /// thủ ở mọi vị trí phím lặp, không chỉ phụ âm đầu (`TypoCorrector.uncontestedRepeatMarkGap`; ca
  /// câu thật, trước GĐ21 giữ phím thô). Cả đường xuôi lẫn sửa ngược khi có từ sau.
  func testRepeatMarkGuessAppliesAtAnyRepeatPosition() {
    for (method, words, expected) in [
      (TypingMethods.Telex, "lucs ddos ddaau bietts", "lúc đó đâu biết "),
      (.VNI, "tinh2 hinh2 cacch", "tình hình cách "),
      (.Telex, "vaf khowi daayj nhieuff", "và khơi dậy nhiều "),
      (.Telex, "cungx nhaanj nguuoon", "cũng nhận nguồn "),
      (.Telex, "hatj gaoj giiuwa truwowngf", "hạt gạo giữa trường "),
    ] {
      let line = Line(method)
      line.type(words)
      XCTAssertEqual(line.text, expected, words)
    }
  }

  /// Chữ lỗi kép vkey đã tự sửa lúc xuống từ theo luật trên vẫn được luật xét lại của sửa ngược đổi
  /// khi từ sau cho thấy cách đọc khác hợp hơn hẳn ("mới biết", "cha của"): sửa ngược không coi chính
  /// chữ đang hiện là một cách sửa đã nhận.
  func testRepeatMarkGuessYieldsToRetroRecheck() {
    for (method, words, expected) in [
      (TypingMethods.Telex, "nayf tooi moiss bieets", "này tôi mới biết "),
      (.VNI, "cao ma2 caa cua3", "cao mà cha của "),
    ] {
      let line = Line(method)
      line.type(words)
      XCTAssertEqual(line.text, expected, words)
    }
  }

  /// Lỗi kép chỉ thêm dấu mà sát nút một cách đọc khác thì vẫn giữ phím thô: `mauxx` "màu" / "mẫu"
  /// (hơn 0,15 điểm), `vacch` "vạch" / "vách" (0,06) — đáp án là chữ thứ hai.
  func testRepeatMarkGuessNeedsLead() {
    for (words, expected) in [
      ("lucs thif vieets mauxx", "lúc thì viết maux "),
      ("sanf vacch", "sàn vacch "),
    ] {
      let line = Line()
      line.type(words)
      XCTAssertEqual(line.text, expected, words)
    }
  }

  /// Phím thừa kề phím dấu thanh vừa gõ (`dropAdjacentExtra`) không có bằng chứng ngữ cảnh được tự
  /// áp khi hơn hạng nhì 0,25 điểm (`TypoCorrector.uncontestedAdjacentExtraGap`; trước GĐ21 cần
  /// 0,75 như chèn phím).
  func testAdjacentExtraGuessAppliesWithSmallLead() {
    for (words, expected) in [
      ("cuar caatsd", "của cất "),
      ("nguwowif bansd", "người bán "),
      ("hocj duwjn", "học dự "),
      ("anh laf mootj thaayfd", "anh là một thầy "),
    ] {
      let line = Line()
      line.type(words)
      XCTAssertEqual(line.text, expected, words)
    }
  }

  /// Phím thừa kề phím dấu sát nút cách đọc khác (`aswn`: "án" hơn "ăn" 0,22 điểm, đáp án "ăn"):
  /// cách biệt không hạ dưới 0,25, giữ phím thô.
  func testAdjacentExtraGuessNeedsSomeLead() {
    let line = Line()
    line.type("chur aswn")
    XCTAssertEqual(line.text, "chủ aswn ")
  }

  // MARK: - Viết tắt kỹ thuật

  /// `ocr` sau chữ Việt từng thành "cỏ" (đảo phím `cor`, nhật ký gõ thật 6.9); `OCR` viết hoa
  /// cũng thế vì nhánh phím thô tự sửa trước luật giữ viết tắt VIẾT HOA của `decide`.
  func testTechAbbreviationOcrIsKept() {
    for (words, expected) in [
      ("dungf ocr", "dùng ocr "), ("chayj ocr", "chạy ocr "), ("tooi ocr", "tôi ocr "),
      ("dungf OCR", "dùng OCR "), ("bawngf OCR", "bằng OCR "), ("ocr ddi", "ocr đi "),
    ] {
      let line = Line()
      line.type(words)
      XCTAssertEqual(line.text, expected, words)
    }
    // Chữ Việt VIẾT HOA gõ thiếu phím vẫn được sửa khi không phải dạng viết tắt.
    let caps = Line()
    caps.type("tooi THHANHF")
    XCTAssertEqual(caps.text, "tôi THÀNH ")
  }

  // MARK: - Tiếng lóng chat đuôi k

  /// Teen-code đuôi `k` (`hok` không, `thik` thích, `bik` biết, `mik` mình) không bị sửa phỏng
  /// đoán, cả lúc xuống từ lẫn sửa ngược theo từ sau (`CommitPolicy.allowsTeenCodeKFix`). Dữ liệu
  /// thật (6.9): `em` + `hok` → "họ" (phím kề `k`→`j`), `hok` → "ho", `thik` → "thi".
  func testTeenCodeKIsNotGuessCorrected() {
    for (words, expected) in [
      ("em hok", "em hok "), ("hok bieets", "hok biết "), ("em hok bieets", "em hok biết "),
      ("anh thik", "anh thik "), ("thik ddi", "thik đi "), ("tooi bik", "tôi bik "),
      ("bik roofi", "bik rồi "), ("cuar mik", "của mik "), ("mik ddi", "mik đi "),
    ] {
      let line = Line()
      line.type(words)
      XCTAssertEqual(line.text, expected, words)
    }
    let vni = Line(.VNI)
    vni.type("em hok bie61t")
    XCTAssertEqual(vni.text, "em hok biết ")
  }

  func testTeenCodeKShape() {
    for raw in ["hok", "thik", "bik", "mik", "nhik", "Hok", "HOK", "khok", "ngok", "quik"] {
      XCTAssertTrue(KeySpaceCorrector.looksLikeTeenCodeK(raw, method: .Telex), raw)
    }
    XCTAssertTrue(KeySpaceCorrector.looksLikeTeenCodeK("hok", method: .VNI))
    // Có phím dấu, cặp dấu mũ, hai nguyên âm (`chok` gõ thừa `k` sau "cho" thì vẫn bị coi là
    // dạng này; `theok`, `coik` thì không), quá dài, quá ngắn, không đuôi `k`, không nguyên âm,
    // hai phụ âm đầu không thành phụ âm đầu: không phải dạng này.
    for raw in ["hojk", "thiks", "howk", "hook", "theok", "coik", "nguoik", "ik", "hk", "hom", "mng",
                "tlik", "ho1k"] {
      XCTAssertFalse(KeySpaceCorrector.looksLikeTeenCodeK(raw, method: .Telex), raw)
    }
    XCTAssertFalse(KeySpaceCorrector.looksLikeTeenCodeK("ho5k", method: .VNI))
  }

  // MARK: - Công tắc phím kề

  func testAdjacentKeySwitchDropsAdjacentKeyCandidates() {
    var env = TypingEnvironment.current
    env.unknownSyllablePolicy = .restoreRaw
    var lookup = TypoCorrector.Lookup.current
    let on = TypoCorrector.rank(
      keys: "bna", method: .Telex, env: env, leftContext: [], lookup: lookup, extended: true)
    XCTAssertTrue(on.candidates.contains { $0.edit == .adjacentKey })
    lookup.adjacentKeyCorrection = false
    let off = TypoCorrector.rank(
      keys: "bna", method: .Telex, env: env, leftContext: [], lookup: lookup, extended: true)
    XCTAssertFalse(off.candidates.contains { $0.edit == .adjacentKey })
    XCTAssertTrue(off.candidates.contains { $0.edit == .insertMark || $0.edit == .dropKey })

    Defaults[.adjacentKeyCorrection] = false
    XCTAssertFalse(TypoCorrector.Lookup.current.adjacentKeyCorrection)
  }

  // MARK: - LeftContext

  func testLeftContextKeepsBrokenWordForOneWord() {
    var ctx = LeftContext()
    let isSyllable: (String) -> Bool = { ["tôi", "làm", "việc"].contains($0) }
    ctx.push("tôi", isSyllable: isSyllable)
    let broken = LeftContext.PreviousWord(
      rawKeys: "lmaf", shown: "lmaf", firstLetterAutoCapitalized: false, appBundleId: "x")
    ctx.push(nil, brokenWord: broken, isSyllable: isSyllable)
    XCTAssertEqual(ctx.words, [])
    XCTAssertEqual(ctx.previous?.contextBefore, ["tôi"])
    var replaced = ctx
    replaced.replacePrevious(with: "Làm")
    XCTAssertEqual(replaced.words, ["tôi", "làm"])
    XCTAssertNil(replaced.previous)
    ctx.push("việc", isSyllable: isSyllable)
    XCTAssertNil(ctx.previous, "chỉ sống tới lần đẩy kế tiếp")
    ctx.push(nil, brokenWord: broken, isSyllable: isSyllable)
    ctx.removeAll()
    XCTAssertNil(ctx.previous)
  }
}
