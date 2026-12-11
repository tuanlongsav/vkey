import XCTest
import Defaults
@testable import VKeyCore
@testable import vkey

// MARK: - ===========================================
// MARK: - WordBuffer Tests
// MARK: - ===========================================

/// Tests for the WordBuffer struct that manages the word state during typing.
/// Covers push/pop/newWord lifecycle, recovery rollback, and previous-word restore.
final class WordBufferTests: XCTestCase {

  private func telexEngine() -> TypingMethod { Telex() }

  /// New buffer is blank and not in recovery.
  func testNewBufferIsEmpty() throws {
    let buffer = WordBuffer()
    XCTAssertTrue(buffer.keys.isEmpty)
    XCTAssertTrue(buffer.wordState.isBlank)
    XCTAssertEqual(buffer.transformed, "")
    XCTAssertFalse(buffer.stopProcessing)
    XCTAssertNil(buffer.previousWordState)
  }

  /// push accumulates raw keys and updates transformed.
  func testPushAccumulatesKeysAndTransforms() throws {
    var buffer = WordBuffer()
    let engine = telexEngine()
    for char in "chaof" {
      buffer.push(char: char, engine: engine, env: .current)
    }
    XCTAssertEqual(String(buffer.keys), "chaof")
    XCTAssertEqual(buffer.transformed, "chào")
    XCTAssertFalse(buffer.stopProcessing)
  }

  /// newWord clears all state but keeps engine reusable.
  func testNewWordClearsState() throws {
    var buffer = WordBuffer()
    let engine = telexEngine()
    for char in "chaof" { buffer.push(char: char, engine: engine, env: .current) }
    XCTAssertEqual(buffer.transformed, "chào")

    buffer.newWord()
    XCTAssertTrue(buffer.keys.isEmpty)
    XCTAssertEqual(buffer.transformed, "")
    XCTAssertNil(buffer.previousWordState)
    XCTAssertFalse(buffer.stopProcessing)
  }

  /// newWord(storePrevious: true) preserves the prior word so backspace can restore it.
  func testNewWordStoresPrevious() throws {
    var buffer = WordBuffer()
    let engine = telexEngine()
    for char in "chaof" { buffer.push(char: char, engine: engine, env: .current) }
    let prior = buffer.transformed

    buffer.newWord(storePrevious: true)
    XCTAssertNotNil(buffer.previousWordState, "previousWordState should be retained")
    XCTAssertEqual(buffer.previousWordState?.transformed, prior)
  }

  /// pop on empty buffer with a previous word restores that word.
  func testPopRestoresPreviousWord() throws {
    var buffer = WordBuffer()
    let engine = telexEngine()
    for char in "chaof" { buffer.push(char: char, engine: engine, env: .current) }
    buffer.newWord(storePrevious: true)

    let (backspaces, diff) = buffer.pop(engine: engine, usesNFC: true, env: .current)
    XCTAssertEqual(backspaces, 0, "OS handles the backspace that triggered restore")
    XCTAssertTrue(diff.isEmpty)
    XCTAssertEqual(buffer.transformed, "chào")
    XCTAssertNil(buffer.previousWordState, "previousWordState consumed on restore")
  }

  /// Single-step rollback: after recovery, a backspace returns to the last valid state.
  func testRecoveryRollbackUndoesRecovery() throws {
    var buffer = WordBuffer()
    let engine = telexEngine()
    for char in "hoof" { buffer.push(char: char, engine: engine, env: .current) }
    XCTAssertEqual(buffer.transformed, "hồ")
    XCTAssertFalse(buffer.stopProcessing)

    // Typing 'z' triggers recovery (invalid Vietnamese syllable continuation).
    buffer.push(char: "z", engine: engine, env: .current)
    XCTAssertTrue(buffer.stopProcessing)
    XCTAssertEqual(buffer.transformed, "hoofz")

    // First pop should rollback the recovery, restoring "hồ".
    _ = buffer.pop(engine: engine, usesNFC: true, env: .current)
    XCTAssertFalse(buffer.stopProcessing)
    XCTAssertEqual(buffer.transformed, "hồ")
  }

  /// Pop without prior recovery removes the last character normally.
  func testPopRemovesLastChar() throws {
    var buffer = WordBuffer()
    let engine = telexEngine()
    for char in "chao" { buffer.push(char: char, engine: engine, env: .current) }
    XCTAssertEqual(buffer.transformed, "chao")

    _ = buffer.pop(engine: engine, usesNFC: true, env: .current)
    XCTAssertEqual(buffer.transformed, "cha")
    XCTAssertEqual(String(buffer.keys), "cha")
  }
}


// MARK: - ===========================================
// MARK: - v4.23 — Backspace / replay ở tầng WordBuffer
// MARK: - ===========================================
final class WordBufferReplayV423Tests: XCTestCase {

  private var defaultsSnapshot = DefaultsSnapshot()

  override func setUp() {
    super.setUp()
    defaultsSnapshot = DefaultsSnapshot(.allowedZWJF, .autoTypoCorrection, .newStyleTonePlacement, .freeMarkModeEnabled)
    // Chốt cấu hình mặc định: kỳ vọng dưới đây đo ở đúng cấu hình này. Bộ test
    // KHÔNG chạy song song nên phải tự pin thay vì tin vào thứ tự lớp.
    Defaults[.allowedZWJF] = true
    Defaults[.autoTypoCorrection] = true
    Defaults[.newStyleTonePlacement] = true
    Defaults[.freeMarkModeEnabled] = false
  }

  override func tearDown() {
    defaultsSnapshot.restore()
    super.tearDown()
  }

  /// P2 — Backspace ngay sau khi commit một từ phải replay CHUỖI PHÍM GỐC.
  ///
  /// `TiengVietState.chuKhongDau` KHÔNG chứa phím dấu (`withTone`/`withMu`/
  /// `withGachD` không push ký tự nào), nên dựng lại `keys` từ nó — cách cũ —
  /// khiến mọi backspace kế tiếp replay một chuỗi phím đã MẤT SẠCH DẤU:
  /// "chào" → "cha", "tiếng" → "tien", "đường" → "duon", kèm cả cụm bị xoá và
  /// gõ lại. `previousKeys` giữ đúng những phím user đã bấm.
  func testP2_BackspaceAfterCommitReplaysOriginalKeys() throws {
    let engine = Telex()
    // (phím, chữ đã commit, keys sau BS#1, chữ sau BS#2)
    let cases: [(String, String, String, String)] = [
      ("chaof", "chào", "chaof", "chao"),
      ("tieengs", "tiếng", "tieengs", "tiêng"),
      ("dduwowngf", "đường", "dduwowngf", "đương"),
    ]

    for (keys, committed, wantKeys, afterSecondBS) in cases {
      var buffer = WordBuffer()
      for c in keys { buffer.push(char: c, engine: engine, env: .current) }
      XCTAssertEqual(buffer.transformed, committed, "Sanity: '\(keys)' phải ra '\(committed)'")

      // Space commit từ (đường `newWord(storePrevious: true)` của handleTextChar).
      buffer.newWord(storePrevious: true)

      // BS#1: xoá dấu cách → khôi phục từ vừa commit vào bộ đệm.
      _ = buffer.pop(engine: engine, usesNFC: true, env: .current)
      XCTAssertEqual(buffer.transformed, committed)
      XCTAssertEqual(String(buffer.keys), wantKeys,
        "'\(keys)': replay phải giữ CẢ phím dấu, không chỉ chuKhongDau")

      // BS#2: bỏ một phím — kết quả phải khớp đường Backspace không qua commit.
      _ = buffer.pop(engine: engine, usesNFC: true, env: .current)
      XCTAssertEqual(buffer.transformed, afterSecondBS,
        "'\(keys)': bỏ 1 phím phải ra '\(afterSecondBS)'")
    }
  }

  /// P2 — pin hành vi CŨ để thấy rõ nó sai ở đâu, và khoá luôn nhánh fallback.
  ///
  /// `previousKeys` rỗng (ai đó gán thẳng `previousWordState` mà không qua
  /// `newWord(storePrevious:)`) thì `pop` quay về đúng công thức cũ. Fallback
  /// đó phải TỒN TẠI để không phá call site lạ, nhưng kết quả của nó chính là
  /// bug: chuỗi phím mất dấu.
  func testP2_EmptyPreviousKeysFallsBackToToneLessReplay() throws {
    let engine = Telex()
    var buffer = WordBuffer()
    for c in "chaof" { buffer.push(char: c, engine: engine, env: .current) }
    buffer.newWord(storePrevious: true)
    buffer.previousKeys = []   // ép đi nhánh fallback = công thức CŨ

    _ = buffer.pop(engine: engine, usesNFC: true, env: .current)
    XCTAssertEqual(String(buffer.keys), "chao",
      "Fallback dựng keys từ chuKhongDau — phím dấu 'f' biến mất")
    _ = buffer.pop(engine: engine, usesNFC: true, env: .current)
    XCTAssertEqual(buffer.transformed, "cha",
      "Đây là kết quả SAI của hành vi cũ, giữ lại để đối chiếu")
  }

  /// P3 — `reconstructState` phải reset `ddToggleStage`.
  ///
  /// Vòng replay cũ ghi vào một biến CỤC BỘ nên `self.ddToggleStage` giữ nguyên
  /// giá trị của từ TRƯỚC khi backspace: "vcdd" → "vcđ" (stage = 1), Backspace
  /// đưa màn hình về "vcd" mà stage vẫn 1 → gõ 'd' lại KHÔNG toggle được nữa
  /// (ra "vcdd"), và mọi 'd' sau đó cũng vậy cho tới hết từ.
  func testP3_ReconstructStateResetsDdToggleStage() throws {
    let engine = Telex()
    var buffer = WordBuffer()
    for c in "vcdd" { buffer.push(char: c, engine: engine, env: .current) }
    XCTAssertEqual(buffer.transformed, "vcđ", "anywhere-dd: 'vcdd' → 'vcđ'")
    XCTAssertEqual(buffer.ddToggleStage, 1)

    _ = buffer.pop(engine: engine, usesNFC: true, env: .current)
    XCTAssertEqual(buffer.transformed, "vcd")
    XCTAssertEqual(buffer.ddToggleStage, 0,
      "Sau replay, stage phải khớp MÀN HÌNH ('vcd' — chưa toggle)")

    buffer.push(char: "d", engine: engine, env: .current)
    XCTAssertEqual(buffer.transformed, "vcđ",
      "Gõ 'd' lại phải toggle được; hành vi cũ kẹt ở 'vcdd'")
  }

  /// GĐ3-3 — ⌫ phải ra đúng kết quả gõ lại các phím còn lại (`reconstructState` ≡ `push`).
  ///
  /// `see` khoá tiếng Anh tức thì; gõ tới phím kế mở khoá (`wasOnlyEnglishRestored`)
  /// ra `sên…`, còn replay cũ chỉ nối phím thô sau khoá nên `seenh` ⌫ ra `seen`.
  func testBackspaceMatchesRetypingAfterEnglishUnlock() throws {
    let engine = Telex()
    let cases: [(keys: String, afterBackspace: String)] = [
      ("seenh", "sên"), ("seens", "sên"), ("seenf", "sên"), ("seenr", "sên"), ("seenj", "sên"),
      ("seenhs", "sênh"), ("seenhf", "sênh"), ("seenhr", "sênh"),
      ("seeps", "sêp"), ("seets", "sêt"), ("seetj", "sêt"), ("seeus", "sêu"),
    ]
    for (keys, want) in cases {
      var typed = WordBuffer()
      for c in keys { typed.push(char: c, engine: engine, env: .current) }
      _ = typed.pop(engine: engine, usesNFC: true, env: .current)

      var retyped = WordBuffer()
      for c in keys.dropLast() { retyped.push(char: c, engine: engine, env: .current) }

      XCTAssertEqual(typed.transformed, want, "'\(keys)' ⌫")
      XCTAssertEqual(typed.transformed, retyped.transformed, "'\(keys)' ⌫ ≠ gõ lại")
      XCTAssertEqual(typed.stopProcessing, retyped.stopProcessing, "'\(keys)' ⌫: stopProcessing")
      XCTAssertEqual(typed.stoppedByEnglishWord, retyped.stoppedByEnglishWord, "'\(keys)' ⌫: khoá English")
    }
  }

  /// P6 — "kr" đã gỡ khỏi `impossible2LetterPrefixes`.
  ///
  /// Nó vừa nằm ở đó vừa nằm trong `TiengViet.PhuAmGhep` và
  /// `TiengVietValidator.ValidInitials` như phụ âm đầu tiếng Việt HỢP LỆ —
  /// mâu thuẫn trực tiếp. `isImpossibleCluster` chạy TRƯỚC validator (và trước
  /// cả Free Mark) nên "kroong" bị khoá raw ngay ở phím 'r' → ra "kroong" thay
  /// vì "Krông" (Krông Pắc, Krông Ana, Krông Bông).
  func testP6_KrPrefixNoLongerBlocksVietnamesePlaceNames() throws {
    let engine = Telex()

    func typed(_ keys: String) -> String {
      var b = WordBuffer()
      for c in keys { b.push(char: c, engine: engine, env: .current) }
      return b.transformed
    }

    XCTAssertEqual(typed("kroong"), "krông", "Krông — tên địa danh Tây Nguyên")
    // Đối chứng: từ tiếng Anh mở đầu "kr" vẫn được validator/lexicon giữ raw,
    // chỉ là khoá muộn hơn 1 phím.
    XCTAssertEqual(typed("krill"), "krill")
    XCTAssertEqual(typed("kraft"), "kraft")
    // Đối chứng cho `testGoNhanhEngineInnovations` (dòng "kr initials"):
    // "krong" không có phím mũ nên vẫn ra "krong" như trước.
    XCTAssertEqual(typed("krong"), "krong")
  }
}


final class InputProcessorRecoveryTests: SpellResetTestCase {
  func testBugTesst() throws {
    let inputProcessor = InputProcessor(method: .Telex)
    inputProcessor.push(char: "t")
    inputProcessor.push(char: "e")
    inputProcessor.push(char: "s")
    XCTAssertEqual(inputProcessor.transformed, "té")
    inputProcessor.push(char: "s")
    XCTAssertEqual(inputProcessor.transformed, "tes")
    XCTAssertTrue(inputProcessor.stopProcessing)
    inputProcessor.push(char: "t")
    XCTAssertEqual(inputProcessor.transformed, "test")
  }

  func testBugTesstBackspace() throws {
    let inputProcessor = InputProcessor(method: .Telex)
    inputProcessor.push(char: "t")
    inputProcessor.push(char: "e")
    inputProcessor.push(char: "s")
    inputProcessor.push(char: "s")
    XCTAssertEqual(inputProcessor.transformed, "tes")
    XCTAssertTrue(inputProcessor.stopProcessing)
    inputProcessor.push(char: "t")
    XCTAssertEqual(inputProcessor.transformed, "test")
    
    // Backspace from "test"
    let _ = inputProcessor.pop(usesNFC: inputProcessor.usesNFCForFocusedField())
    XCTAssertEqual(inputProcessor.transformed, "tes")
    XCTAssertTrue(inputProcessor.stopProcessing)
  }

  // MARK: - InputProcessor Recovery Rollback Tests

  func testInputProcessorRecoveryRollback() throws {
    let inputProcessor = InputProcessor(method: .Telex)

    // Type "hồ" (hoof)
    inputProcessor.push(char: "h")
    inputProcessor.push(char: "o")
    inputProcessor.push(char: "o")
    inputProcessor.push(char: "f")
    XCTAssertEqual(inputProcessor.transformed, "hồ")
    XCTAssertFalse(inputProcessor.stopProcessing)

    // Type "z" -> triggers recovery
    inputProcessor.push(char: "z")
    XCTAssertTrue(inputProcessor.stopProcessing)
    XCTAssertEqual(inputProcessor.transformed, "hoofz")

    // Backspace
    let (numBackspaces, diffChars) = inputProcessor.pop(usesNFC: inputProcessor.usesNFCForFocusedField())

    // "hoofz" and "hồ" share "h"
    // "hoofz" is ["h", "o", "o", "f", "z"] (5 chars)
    // "hồ" is ["h", "ồ"] (2 chars)
    // Common prefix "h" (1 char)
    // Backspaces: 5 - 1 = 4
    XCTAssertEqual(numBackspaces, 4, "numBackspaces should be 4")
    XCTAssertEqual(String(diffChars), "ồ", "diffChars should be ồ")
    XCTAssertEqual(inputProcessor.transformed, "hồ", "transformed should be hồ")
    XCTAssertFalse(inputProcessor.stopProcessing, "stopProcessing should be false")
  }

  func testImpossibleConsonantClustersTelex() throws {
    let snapshot = DefaultsSnapshot(.allowedZWJF)
    Defaults[.allowedZWJF] = false
    defer { snapshot.restore() }

    // 1. Double letter impossible prefixes (e.g. street, plural, class, block)
    XCTAssertEqual(transform_text_telex(for: "street"), "street")
    XCTAssertEqual(transform_text_telex(for: "plural"), "plural")
    XCTAssertEqual(transform_text_telex(for: "clear"), "clear")
    XCTAssertEqual(transform_text_telex(for: "block"), "block")
    XCTAssertEqual(transform_text_telex(for: "fly"), "fly")
    XCTAssertEqual(transform_text_telex(for: "green"), "green")

    // 2. Letters f, j, z starting a word (e.g. fast, jail, zone)
    XCTAssertEqual(transform_text_telex(for: "fast"), "fast")
    XCTAssertEqual(transform_text_telex(for: "jail"), "jail")
    XCTAssertEqual(transform_text_telex(for: "zone"), "zone")

    // 3. Normal Telex words are processed fine (e.g. ddieemr -> điểm, song -> song)
    XCTAssertEqual(transform_text_telex(for: "song"), "song")
    XCTAssertEqual(transform_text_telex(for: "ddieemr"), "điểm")
  }

  func testImpossibleConsonantClustersVni() throws {
    let snapshot = DefaultsSnapshot(.allowedZWJF)
    Defaults[.allowedZWJF] = false
    defer { snapshot.restore() }

    // 1. Double letter impossible prefixes in VNI
    XCTAssertEqual(transform_text_vni(for: "street"), "street")
    XCTAssertEqual(transform_text_vni(for: "plural"), "plural")
    XCTAssertEqual(transform_text_vni(for: "clear"), "clear")

    // 2. Starting letter 'w' is bypassed in VNI (w is impossible in VNI)
    XCTAssertEqual(transform_text_vni(for: "word"), "word")

    // 3. Normal VNI words work fine (e.g. d9ie6m3 -> điểm)
    XCTAssertEqual(transform_text_vni(for: "d9ie6m3"), "điểm")
  }

  func testImpossibleConsonantClusterRollback() throws {
    let inputProcessor = InputProcessor(method: .Telex)
    
    // Type "s" -> valid Vietnamese consonant prefix so far
    inputProcessor.push(char: "s")
    XCTAssertFalse(inputProcessor.stopProcessing)
    XCTAssertEqual(inputProcessor.transformed, "s")
    
    // Type "t" -> "st" becomes an impossible consonant prefix! It enters recovery/bypass
    inputProcessor.push(char: "t")
    XCTAssertTrue(inputProcessor.stopProcessing)
    XCTAssertEqual(inputProcessor.transformed, "st")
    
    // Type "r" -> still in recovery/bypass
    inputProcessor.push(char: "r")
    XCTAssertTrue(inputProcessor.stopProcessing)
    XCTAssertEqual(inputProcessor.transformed, "str")
    
    // Press backspace -> rolls back to "st", still in recovery/bypass
    let (bs1, diff1) = inputProcessor.pop(usesNFC: inputProcessor.usesNFCForFocusedField())
    XCTAssertEqual(bs1, 0)
    XCTAssertEqual(diff1, [])
    XCTAssertTrue(inputProcessor.stopProcessing)
    XCTAssertEqual(inputProcessor.transformed, "st")
    
    // Press backspace again -> rolls back to "s", which is valid, so recovery disarms!
    let (bs2, diff2) = inputProcessor.pop(usesNFC: inputProcessor.usesNFCForFocusedField())
    XCTAssertEqual(bs2, 0)
    XCTAssertEqual(diff2, [])
    XCTAssertFalse(inputProcessor.stopProcessing)
    XCTAssertEqual(inputProcessor.transformed, "s")
  }
}

// MARK: - ===========================================
// MARK: - Commit-Time Replacement vs previousWordState
// MARK: - ===========================================

/// Mọi đường commit tự THAY chữ trên màn hình (macro bung, spell auto-correct)
/// đều để lại `wordState` giữ chữ user gõ chứ không phải chữ đang hiển thị.
/// Lưu state lệch đó làm `previousWordState` là bug: `WordBuffer.pop` (nhánh
/// `keys.isEmpty`) dựng nó ngược vào buffer khi user Backspace ngay sau đó, nên
/// mọi diff kế tiếp được tính trên đoạn text KHÔNG có trên màn hình → phá chữ.
final class CommitReplacementPreviousWordStateTests: XCTestCase {

  private var defaultsSnapshot = DefaultsSnapshot()

  override func setUp() {
    super.setUp()
    defaultsSnapshot = DefaultsSnapshot(.spellCheckEnabled, .englishAutoRestoreEnabled, .useEnVnReference)
    Defaults[.spellCheckEnabled] = true
    Defaults[.englishAutoRestoreEnabled] = true
    // "arm"/"usa" KHÔNG nằm trong danh sách EN nhúng sẵn — chỉ có trong gói từ
    // điển tải về ~/Library/Application Support/vkey/lexicon. Máy chưa tải gói
    // (cài mới) thì "ẢM"/"ÚA" là từ Việt hợp lệ và không có gì để khôi phục,
    // nên test đỏ theo máy chứ không theo code. Nạp thẳng hai từ vào bảng
    // tham chiếu Anh-Việt (đường `useEnVnReference` của nhánh viết tắt).
    Defaults[.useEnVnReference] = true
    EnVnReference.shared.load(en2vn: ["arm": ["cánh tay"], "usa": ["Hoa Kỳ"]], vn2en: nil)
  }

  override func tearDown() {
    defaultsSnapshot.restore()
    // Trả bảng tham chiếu về đúng nội dung gói từ điển của máy (reload chạy
    // đồng bộ khi đang test).
    LexiconManager.shared.reload()
    super.tearDown()
  }

  /// Gõ "ARM": Telex coi R giữa hai phụ âm là dấu hỏi → "ẢM". Ở phím kết từ,
  /// spell decision nhận ra initialism tiếng Anh và gõ lại "ARM" lên màn hình
  /// (`.restoreRawEnglish`). Sau bước đó màn hình là "ARM" còn `wordState` vẫn
  /// là "ẢM" — đúng kiểu lệch đã vá ở macro, nên KHÔNG được lưu previous.
  func testEnglishRestoreCommitDoesNotStoreStaleWordState() throws {
    let p = InputProcessor(method: .Telex)
    p.newWord()
    for c in "ARM" { p.push(char: c) }
    XCTAssertEqual(p.transformed, "ẢM", "Telex: R giữa các phụ âm = dấu hỏi")

    XCTAssertTrue(
      p.applySpellDecisionAndAdvance(endingChar: " ", swallowEndingChar: true),
      "Spell decision phải restore 'ARM' — vkey tự gửi thay thế")
    XCTAssertNil(
      p.previousWordState,
      "Màn hình đang là 'ARM' còn wordState giữ 'ẢM' — lưu lại là dựng chữ cũ")

    // Backspace ngay sau đó chỉ xoá dấu cách (OS tự xử lý, trả về 0/rỗng) và
    // buffer phải TRỐNG, không được hồi sinh "ẢM".
    let (backspaces, diffChars) = p.pop(usesNFC: true)
    XCTAssertEqual(backspaces, 0)
    XCTAssertTrue(diffChars.isEmpty)
    XCTAssertEqual(p.transformed, "", "Buffer phải trống sau Backspace")
    XCTAssertTrue(p.wordState.isBlank)
  }

  /// Nhánh `.suggest` (thay từ gõ bằng từ trong từ điển) thoát cùng một cửa
  /// `return true`, nên dùng chung bảo đảm: hễ `applySpellDecisionAndAdvance`
  /// báo đã thay chữ thì không có `previousWordState` nào được giữ lại.
  func testAnyAppliedSpellReplacementLeavesNoPreviousWordState() throws {
    for word in ["ARM", "USA"] {
      let p = InputProcessor(method: .Telex)
      p.newWord()
      for c in word { p.push(char: c) }
      guard p.applySpellDecisionAndAdvance(endingChar: " ", swallowEndingChar: true) else {
        XCTFail("'\(word)' phải đi qua đường thay chữ ở commit")
        continue
      }
      XCTAssertNil(p.previousWordState, "'\(word)': không được giữ state trước khi sửa")
    }
  }

  /// Hậu quả cụ thể của hành vi CŨ, pin ở mức `WordBuffer`: `storePrevious:
  /// true` làm Backspace dựng lại "ẢM" vào buffer trong khi màn hình là "ARM";
  /// `storePrevious: false` để buffer trống như mong đợi.
  func testStoredStaleStateResurrectsPreReplacementWord() throws {
    let engine = Telex()

    var oldBehavior = WordBuffer()
    for c in "ARM" { oldBehavior.push(char: c, engine: engine, env: .current) }
    oldBehavior.newWord(storePrevious: true)
    _ = oldBehavior.pop(engine: engine, usesNFC: true, env: .current)
    XCTAssertEqual(
      oldBehavior.transformed, "ẢM",
      "Hành vi cũ: Backspace hồi sinh 'ẢM' dù màn hình hiển thị 'ARM'")

    var newBehavior = WordBuffer()
    for c in "ARM" { newBehavior.push(char: c, engine: engine, env: .current) }
    newBehavior.newWord(storePrevious: false)
    _ = newBehavior.pop(engine: engine, usesNFC: true, env: .current)
    XCTAssertEqual(newBehavior.transformed, "", "Hành vi mới: buffer trống")
    XCTAssertTrue(newBehavior.keys.isEmpty)
  }

  /// Macro trên đường Space (`handleTaskKey`) phải cùng quy tắc với đường dấu
  /// câu (`handleTextChar`): sau khi bung, màn hình là phần bung còn `wordState`
  /// giữ trigger. Space là phím bung macro phổ biến nhất.
  func testMacroExpansionOnSpaceKeepsNoPreviousWordState() throws {
    let snapshot = DefaultsSnapshot(.macros, .macroEnabled)
    defer { snapshot.restore() }
    Defaults[.macroEnabled] = true
    Defaults[.macros] = [Macro(from: "dc", to: "địa chỉ")]

    let p = InputProcessor(method: .Telex)
    p.newWord()
    for c in "dc" { p.push(char: c) }
    XCTAssertEqual(p.transformed, "dc")

    XCTAssertTrue(
      p.expandMacroAndAdvance(endingChar: " "),
      "Macro 'dc' phải bung ở phím Space")
    XCTAssertNil(p.previousWordState, "Trigger 'dc' không được lưu sau khi bung macro")

    let (backspaces, diffChars) = p.pop(usesNFC: true)
    XCTAssertEqual(backspaces, 0)
    XCTAssertTrue(diffChars.isEmpty)
    XCTAssertEqual(p.transformed, "", "Backspace sau macro không được hồi sinh 'dc'")
  }
}

// MARK: - Phím dấu gỡ dấu không liền kề (không được nuốt phím)

/// `ootoo` ("ôtô") từng ra "ôt": phím `o` thứ ba gỡ mũ của cặp `oo` đầu dù không gõ liền
/// (`ôt` → `ot`, phím biến mất), rồi phím thứ tư đặt lại mũ và huỷ dấu kiểu gõ đúp không nối
/// phím thô → mất 2 phím. Gỡ một dấu do phím KHÔNG liền trước đặt = các phím không còn là
/// một âm tiết → khoá phím thô như `eekip` / VNI `o6to6`, ⌫ về lại chữ trước đó.
final class NonAdjacentMarkToggleTests: SpellResetTestCase {

  func testTelexNonAdjacentCircumflexRepeatKeepsEveryKey() {
    XCTAssertEqual(telex("ootoo"), "ootoo")
    XCTAssertEqual(telex("ooto"), "ooto")
    XCTAssertEqual(telex("aataa"), "aataa")
    XCTAssertEqual(telex("eetee"), "eetee")
    XCTAssertEqual(telex("oocoo"), "oocoo")
    XCTAssertEqual(telex("ootoos"), "ootoos")
    XCTAssertEqual(telex("ootoox"), "ootoox")
    XCTAssertEqual(telex("tieetee"), "tieetee")
  }

  func testTelexNonAdjacentHornBreveAndToneRepeatKeepsEveryKey() {
    XCTAssertEqual(telex("tuwtw"), "tuwtw")
    XCTAssertEqual(telex("awtw"), "awtw")
    XCTAssertEqual(telex("tasts"), "tasts")
    XCTAssertEqual(telex("tastss"), "tastss")
  }

  func testVniNonAdjacentMarkRepeatKeepsEveryKey() {
    XCTAssertEqual(vni("o6to6"), "o6to6")
    XCTAssertEqual(vni("o6t6"), "o6t6")
    XCTAssertEqual(vni("o6t66"), "o6t66")
    XCTAssertEqual(vni("ta1t1"), "ta1t1")
    XCTAssertEqual(vni("to7t7"), "to7t7")
  }

  /// Đối chứng: huỷ dấu gõ đúp liền kề, đặt mũ muộn, đổi thanh giữ nguyên hành vi.
  func testAdjacentCancelAndLateMarksUnchanged() {
    XCTAssertEqual(telex("ooo"), "oo")
    XCTAssertEqual(telex("tass"), "tas")
    XCTAssertEqual(telex("uww"), "uw")
    XCTAssertEqual(telex("benhe"), "bênh")
    XCTAssertEqual(telex("tieengs"), "tiếng")
    XCTAssertEqual(telex("tasf"), "tà")
    XCTAssertEqual(telex("ddoongf"), "đồng")
    XCTAssertEqual(vni("o66"), "o6")
    XCTAssertEqual(vni("a11"), "a1")
    XCTAssertEqual(vni("benh6"), "bênh")
  }

  /// Xuống từ bằng Space thật: không bước nào sau đó (chính tả, tự sửa) làm mất phím.
  func testSpaceAfterNonAdjacentToggleKeepsEveryKey() {
    let snapshot = MeasurementTyping.applyMeasurementDefaults()
    defer { snapshot.restore() }
    for (method, raw) in [(TypingMethods.Telex, "ootoo"), (.Telex, "aataa"), (.Telex, "eetee"),
                          (.Telex, "oocoo"), (.VNI, "o6to6"), (.VNI, "o6t6")] {
      let outcome = MeasurementTyping.runSingle(method: method, context: [], raw: raw)
      XCTAssertEqual(outcome.rawTyped, raw, "\(method) \(raw)")
      XCTAssertEqual(outcome.final, raw, "\(method) \(raw) sau Space")
    }
  }

  /// ⌫ sau khi khoá phím thô quay về đúng chữ trước phím gỡ dấu.
  func testBackspaceAfterNonAdjacentToggleRollsBack() {
    let p = InputProcessor(method: .Telex)
    p.newWord()
    for c in "ooto" { p.push(char: c) }
    XCTAssertEqual(p.transformed, "ooto")
    XCTAssertTrue(p.stopProcessing)
    _ = p.pop(usesNFC: true)
    XCTAssertEqual(p.transformed, "ôt")
    XCTAssertFalse(p.stopProcessing)
    p.push(char: "o")
    p.push(char: "o")
    XCTAssertEqual(p.transformed, "ootoo")
  }
}

/// Phím huỷ dấu gõ đúp trên chữ đang hiện phím thô vì là từ tiếng Anh (`toto`, `see`,
/// `data`). Vòng phát lại đọc các phím thành tiếng Việt (`toto` → "tôt") nên phím kế
/// (`o`) là huỷ dấu liền kề, nhưng màn hình chưa từng hiện dấu đó: trước đây phím huỷ bị
/// nuốt cùng một chữ (`totoo` → "tot", `seee` → "se", `dataa` → "dat"), và mọi phím sau
/// đó cũng bị đọc trên chữ đã mất phím (`dataab` → "datb").
final class EnglishLockedCancelKeyTests: SpellResetTestCase {

  func testCancelKeyOnEnglishLockedWordAppendsRaw() {
    XCTAssertEqual(telex("totoo"), "totoo")
    XCTAssertEqual(telex("seee"), "seee")
    XCTAssertEqual(telex("dataa"), "dataa")
  }

  func testKeysAfterCancelOnEnglishLockedWordStayRaw() {
    XCTAssertEqual(telex("seeee"), "seeee")
    XCTAssertEqual(telex("seeen"), "seeen")
    XCTAssertEqual(telex("dataaa"), "dataaa")
    XCTAssertEqual(telex("dataab"), "dataab")
  }

  /// Đối chứng: khoá English rồi phím dấu đọc lại thành tiếng Việt vẫn như cũ (`long` +
  /// `f` → "lòng"); cặp phím thanh gõ đúp vốn đã nối thô (`off`, `offf`); chữ không khoá
  /// English giữ luật huỷ dấu liền kề (`teee` → "tee", `tooo` → "too").
  func testEnglishReplayAndAdjacentCancelUnchanged() {
    XCTAssertEqual(telex("toto"), "toto")
    XCTAssertEqual(telex("see"), "see")
    XCTAssertEqual(telex("data"), "data")
    XCTAssertEqual(telex("longf"), "lòng")
    XCTAssertEqual(telex("dataj"), "dật")
    XCTAssertEqual(telex("sees"), "sế")
    XCTAssertEqual(telex("ofs"), "ó")
    XCTAssertEqual(telex("keeps"), "kếp")
    XCTAssertEqual(telex("off"), "off")
    XCTAssertEqual(telex("offf"), "offf")
    XCTAssertEqual(telex("teee"), "tee")
    XCTAssertEqual(telex("tooo"), "too")
    XCTAssertEqual(telex("ooo"), "oo")
    XCTAssertEqual(telex("tass"), "tas")
    XCTAssertEqual(telex("uww"), "uw")
    XCTAssertEqual(telex("benhe"), "bênh")
    XCTAssertEqual(telex("tasf"), "tà")
    XCTAssertEqual(telex("dduwowcj"), "được")
    XCTAssertEqual(vni("o66"), "o6")
    XCTAssertEqual(vni("a11"), "a1")
  }

  /// Đổi dấu rồi huỷ dấu mới bằng phím liền kề: phím dấu bị thay là phím dấu đã dùng
  /// (như `tasf` → "tà"), phím huỷ thành chữ. Không mất phím, giữ nguyên.
  func testMarkReplacedThenCancelledUnchanged() {
    XCTAssertEqual(telex("aaww"), "aw")
    XCTAssertEqual(telex("aawwa"), "awa")
    XCTAssertEqual(telex("tasff"), "taf")
    XCTAssertEqual(vni("a688"), "a8")
    XCTAssertEqual(vni("a6888"), "a88")
    XCTAssertEqual(vni("ta122"), "ta2")
  }

  /// ⌫ sau phím huỷ nối thô về lại đúng chữ tiếng Anh trước đó.
  func testBackspaceAfterCancelOnEnglishLockedWord() {
    let p = InputProcessor(method: .Telex)
    p.newWord()
    for c in "totoo" { p.push(char: c) }
    XCTAssertEqual(p.transformed, "totoo")
    _ = p.pop(usesNFC: true)
    XCTAssertEqual(p.transformed, "toto")
    p.push(char: "o")
    XCTAssertEqual(p.transformed, "totoo")
  }

  /// Bất biến: gõ thêm một hoặc hai phím sau mọi từ tiếng Anh khoá thô, chữ trên màn hình
  /// không bao giờ ít chữ cái hơn khi gõ lại đúng các phím đó thành tiếng Việt từ đầu
  /// (không khoá English), nơi phím dấu đã đặt dấu mới không thành chữ.
  func testEnglishLockedWordPlusKeysNeverShorterThanVietnameseReading() {
    var vietnameseOnly = TypingEnvironment.current
    vietnameseOnly.isInstantRestoreEnglish = { _ in false }
    let engine = TypingMethods.Telex.makeEngine()
    func vietnameseReading(_ keys: String) -> String {
      var buffer = WordBuffer()
      for c in keys { buffer.push(char: c, engine: engine, env: vietnameseOnly) }
      return buffer.transformed
    }
    let letters = "abcdefghijklmnopqrstuvwxyz"
    let words = EmbeddedLexiconData.englishWords.sorted()
      .filter { $0.allSatisfy { ("a"..."z").contains($0) } && telex($0) == $0 }
    XCTAssertGreaterThan(words.count, 100)
    var failures: [String] = []
    for word in words {
      var tails = letters.map { String($0) }
      tails += letters.map { "\($0)\($0)" }
      for tail in tails {
        let keys = word + tail
        let shown = telex(keys).precomposedStringWithCanonicalMapping
        let reading = vietnameseReading(keys).precomposedStringWithCanonicalMapping
        if shown.count < reading.count { failures.append("\(keys) → \(shown) (đọc: \(reading))") }
      }
    }
    XCTAssertEqual(failures, [], "\(failures.count) chuỗi mất phím")
  }

  /// Xuống từ bằng Space thật: chữ gõ ra giữ đủ phím.
  func testSpaceAfterCancelOnEnglishLockedWordKeepsEveryKey() {
    let snapshot = MeasurementTyping.applyMeasurementDefaults()
    defer { snapshot.restore() }
    for raw in ["totoo", "seee", "dataa"] {
      let outcome = MeasurementTyping.runSingle(method: .Telex, context: [], raw: raw)
      XCTAssertEqual(outcome.rawTyped, raw, raw)
    }
  }
}
