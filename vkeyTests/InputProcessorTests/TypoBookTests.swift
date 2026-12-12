import Defaults
import XCTest

@testable import VKeyCore
@testable import vkey

/// Sổ lỗi gõ cá nhân (GĐ10 giai đoạn 2): máy trạng thái bỏ sót / sửa sai, mô hình nhiều tuần,
/// cặp được tin khi tự sửa, và ghi ca thật qua phím ⌫ / gõ lại.
final class TypoMissTrackerTests: XCTestCase {
  private let real: (String) -> Bool = { _ in true }

  func testDamerauCountsAdjacentSwapAsOne() {
    XCTAssertEqual(StringDistance.damerauLevenshtein("bnaj", "banj"), 1)
    XCTAssertEqual(StringDistance.damerauLevenshtein("sinhh", "sinhs"), 1)
    XCTAssertEqual(StringDistance.damerauLevenshtein("", "abc"), 3)
    XCTAssertEqual(StringDistance.damerauLevenshtein("toooi", "tooi"), 1)
  }

  func testRestorableEditThenRetypeIsMiss() {
    var t = TypoMissTracker()
    t.armKept(rawKeys: "bnaj", shown: "bnaj", restorable: true)
    t.backspace(keysBefore: 0, keysAfter: 4)  // ⌫ qua dấu cách dựng lại chữ
    t.backspace(keysBefore: 4, keysAfter: 3)
    t.backspace(keysBefore: 3, keysAfter: 2)
    t.letter(keysBefore: 2)
    XCTAssertEqual(
      t.resolve(rawKeys: "banj", final: "bạn", isRealSyllable: real),
      .missed(rawKeys: "bnaj", word: "bạn"))
    XCTAssertFalse(t.isArmed)
  }

  func testLetterRightAfterSpaceCancels() {
    var t = TypoMissTracker()
    t.armKept(rawKeys: "bnaj", shown: "bnaj", restorable: true)
    t.letter(keysBefore: 0)
    XCTAssertFalse(t.isArmed)
    XCTAssertNil(t.resolve(rawKeys: "banj", final: "bạn", isRealSyllable: real))
  }

  func testBackspacePastTheWordCancels() {
    var t = TypoMissTracker()
    t.armKept(rawKeys: "bnaj", shown: "bnaj", restorable: true)
    t.backspace(keysBefore: 0, keysAfter: 4)
    for n in stride(from: 4, to: 0, by: -1) { t.backspace(keysBefore: n, keysAfter: n - 1) }
    XCTAssertTrue(t.isArmed, "xoá hết chữ vẫn còn theo dõi")
    t.backspace(keysBefore: 0, keysAfter: 0)  // lùi sang chữ trước
    XCTAssertFalse(t.isArmed)
  }

  func testNonRestorableNeedsExactWholeWordDeletion() {
    func run(backspaces: Int) -> TypoMissTracker.Outcome? {
      var t = TypoMissTracker()
      t.armKept(rawKeys: "kaaf", shown: "kaaf", restorable: false)
      for _ in 0..<backspaces { t.backspace(keysBefore: 0, keysAfter: 0) }
      t.letter(keysBefore: 0)
      return t.resolve(rawKeys: "kaf", final: "cà", isRealSyllable: real)
    }
    XCTAssertEqual(run(backspaces: 5), .missed(rawKeys: "kaaf", word: "cà"), "4 chữ + dấu cách")
    XCTAssertNil(run(backspaces: 4), "còn sót một chữ trên màn hình")
    XCTAssertNil(run(backspaces: 6), "xoá lấn sang chữ trước")
  }

  func testResolveFilters() {
    func resolve(_ raw: String, _ final: String, realWord: Bool = true) -> TypoMissTracker.Outcome? {
      var t = TypoMissTracker()
      t.armKept(rawKeys: "bnaj", shown: "bnaj", restorable: true)
      t.backspace(keysBefore: 0, keysAfter: 4)
      return t.resolve(rawKeys: raw, final: final, isRealSyllable: { _ in realWord })
    }
    XCTAssertNil(resolve("bnaj", "bnaj"), "giữ nguyên phím")
    XCTAssertNil(resolve("baans", "bấn"), "cách quá 2 phím")
    XCTAssertNil(resolve("banj", "bạn", realWord: false), "chữ gõ lại không có thật")
    XCTAssertNil(resolve("bnajj", "bnaj"), "chữ trên màn hình không đổi")
  }

  func testUndoneThenDifferentWordIsWrongCorrection() {
    func resolve(_ raw: String, _ final: String) -> TypoMissTracker.Outcome? {
      var t = TypoMissTracker()
      t.armUndone(rawKeys: "sinhh", corrected: "sinh")
      t.backspace(keysBefore: 5, keysAfter: 4)
      return t.resolve(rawKeys: raw, final: final, isRealSyllable: real)
    }
    XCTAssertEqual(
      resolve("sinhs", "sính"),
      .wrongCorrection(rawKeys: "sinhh", corrected: "sinh", intended: "sính"))
    XCTAssertNil(resolve("sinh", "sinh"), "gõ lại đúng chữ đã sửa: lần sửa đó đúng")
    XCTAssertNil(resolve("sinhh", "sinhh"), "giữ phím thô: luật C, không ghi ở đây")
  }

  func testTrustedPairsLookupIsCaseInsensitive() {
    let pairs = TrustedTypoPairs(["bnaj": "bạn"])
    XCTAssertEqual(pairs.word(forRawKeys: "BNAJ"), "bạn")
    XCTAssertNil(TrustedTypoPairs.empty.word(forRawKeys: "bnaj"))
  }
}

final class TypoBookModelTests: XCTestCase {
  func testTrustNeedsThreeConfirmationsAndNoUndo() {
    var book = TypoBookModel()
    book.recordApplied(raw: "bnaj", word: "bạn")
    book.recordMissed(raw: "bnaj", word: "bạn")
    XCTAssertTrue(book.trustedPairs().isEmpty, "mới 2 lần")
    book.recordMissed(raw: "BNAJ", word: "Bạn")
    XCTAssertEqual(book.trustedPairs(), TrustedTypoPairs(["bnaj": "bạn"]), "sửa + bỏ sót cùng tính, không phân hoa thường")
    book.recordUndone(raw: "bnaj", word: "bạn")
    XCTAssertTrue(book.trustedPairs().isEmpty, "đã bị hoàn tác thì thôi tin")
  }

  func testAppliedAloneIsNotTrusted() {
    var book = TypoBookModel()
    for _ in 0..<5 { book.recordApplied(raw: "bnaj", word: "bạn") }
    XCTAssertTrue(book.trustedPairs().isEmpty, "chỉ vkey tự sửa, chưa lần nào người gõ tự gõ lại")
    book.recordMissed(raw: "bnaj", word: "bạn")
    XCTAssertEqual(book.trustedPairs().word(forRawKeys: "bnaj"), "bạn")
  }

  func testDecayFadesOldEntries() {
    var book = TypoBookModel(decayedWeekId: "2026-W40")
    for _ in 0..<3 { book.recordApplied(raw: "bnaj", word: "bạn") }
    book.recordUndone(raw: "khoongg", word: "không")
    book.decay(toWeek: "2026-W41")
    XCTAssertEqual(book.entries[TypoBookModel.key(raw: "bnaj", word: "bạn")]?.applied ?? 0, 2.4, accuracy: 1e-9)
    XCTAssertTrue(book.trustedPairs().isEmpty, "phai dưới ngưỡng")
    book.decay(toWeek: "2026-W49")
    XCTAssertNil(book.entries[TypoBookModel.key(raw: "khoongg", word: "không")], "0.8^9 < 0.2: bỏ")
  }

  func testTrustedPairPrefersMoreEvidence() {
    var book = TypoBookModel()
    for _ in 0..<3 { book.recordMissed(raw: "tooi", word: "tôi") }
    for _ in 0..<5 { book.recordMissed(raw: "tooi", word: "tối") }
    XCTAssertEqual(book.trustedPairs().word(forRawKeys: "tooi"), "tối")
  }

  func testMergeTakesMaxPerFieldAndSeedReadsWeeklyLog() throws {
    var a = TypoBookModel()
    a.recordApplied(raw: "bnaj", word: "bạn")
    var b = TypoBookModel()
    b.recordMissed(raw: "bnaj", word: "bạn")
    b.recordMissed(raw: "bnaj", word: "bạn")
    a.merge(b)
    XCTAssertEqual(a.entries[TypoBookModel.key(raw: "bnaj", word: "bạn")], .init(applied: 1, missed: 2, undone: 0))

    var seeded = TypoBookModel()
    seeded.seed(fromWeeklyLog: ["khoongg\tkhông": 4, "hỏng": 2])
    XCTAssertEqual(seeded.entries.count, 1)
    XCTAssertTrue(seeded.trustedPairs().isEmpty, "nạp từ nhật ký cũ: dừng dưới ngưỡng tin")
    seeded.recordApplied(raw: "khoongg", word: "không")
    XCTAssertTrue(seeded.trustedPairs().isEmpty, "đủ 3 lần tự sửa nhưng chưa bỏ sót lần nào")
    seeded.recordMissed(raw: "khoongg", word: "không")
    XCTAssertEqual(seeded.trustedPairs().word(forRawKeys: "khoongg"), "không")

    let data = try JSONEncoder.statsIndented.encode(seeded)
    XCTAssertEqual(try JSONDecoder.statsConfigured.decode(TypoBookModel.self, from: data), seeded)
  }

  func testStatisticsPersistsBookAcrossInstances() {
    let dir = FileManager.default.temporaryDirectory
      .appendingPathComponent("vkey-typobook-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let snapshot = DefaultsSnapshot(.statisticsEnabled)
    defer { snapshot.restore() }
    Defaults[.statisticsEnabled] = true

    let stats = UsageStatistics(storageDir: dir, isSecureInput: { false })
    for _ in 0..<3 { stats.recordTypoMissed(raw: "bnaj", word: "bạn") }
    XCTAssertEqual(stats.typoBookEntries().first?.missed, 3)
    XCTAssertEqual(stats.trustedTypoPairs().word(forRawKeys: "bnaj"), "bạn")
    stats.flushSynchronously()

    let reopened = UsageStatistics(storageDir: dir, isSecureInput: { false })
    XCTAssertEqual(reopened.trustedTypoPairs().word(forRawKeys: "bnaj"), "bạn")
    Defaults[.statisticsEnabled] = false
    XCTAssertTrue(reopened.trustedTypoPairs().isEmpty, "tắt thống kê: không tin cặp nào")
    reopened.recordTypoMissed(raw: "kaaf", word: "cà")
    XCTAssertEqual(reopened.typoBookEntries().count, 1, "tắt thống kê: không ghi")
  }

  func testBackupRoundTripKeepsBook() throws {
    var book = TypoBookModel()
    book.recordMissed(raw: "bnaj", word: "bạn")
    let export = UserDataExport(typoBook: book)
    let data = try JSONEncoder().encode(export)
    let decoded = try JSONDecoder().decode(UserDataExport.self, from: data)
    XCTAssertEqual(decoded.typoBook, book)
    // Bản sao lưu cũ không có trường này.
    let legacy = try JSONDecoder().decode(UserDataExport.self, from: try JSONEncoder().encode(UserDataExport()))
    XCTAssertNil(legacy.typoBook)
  }
}

/// Ghi ca thật qua phím (⌫ / gõ lại) và tin cặp khi tự sửa, trên `UsageStatistics.shared`.
final class TypoBookInputTests: SpellResetTestCase {
  private var snapshot: DefaultsSnapshot?

  override func setUp() {
    super.setUp()
    snapshot = DefaultsSnapshot(
      .typoCorrectionExceptions, .typoUndoOnce, .autoTypoCorrection, .statisticsEnabled)
    Defaults[.typoCorrectionExceptions] = []
    Defaults[.typoUndoOnce] = []
    Defaults.reset(.autoTypoCorrection)
    UsageStatistics.shared.clearAll()
    Defaults[.statisticsEnabled] = true
  }

  override func tearDown() {
    UsageStatistics.shared.clearAll()
    snapshot?.restore()
    super.tearDown()
  }

  private static let keyCodes: [Character: UInt16] = [
    "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11,
    "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "o": 31, "u": 32, "i": 34, "p": 35,
    "l": 37, "j": 38, "k": 40, "n": 45, "m": 46, " ": 49,
  ]
  private static let deleteKey: UInt16 = 51

  private func press(_ p: InputProcessor, _ code: UInt16, shift: Bool = false) {
    let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: true)!
    event.flags = shift ? .maskShift : []
    _ = p.handleEvent(event: event)
  }

  private func type(_ p: InputProcessor, _ text: String) {
    for c in text {
      let lower = Character(c.lowercased())
      press(p, Self.keyCodes[lower]!, shift: c.isUppercase)
    }
  }

  private func backspace(_ p: InputProcessor, _ n: Int) {
    for _ in 0..<n { press(p, Self.deleteKey) }
  }

  private func book() -> [UsageStatistics.TypoBookEntry] {
    UsageStatistics.shared.typoBookEntries()
  }

  private func processor() -> InputProcessor {
    let p = InputProcessor(method: .Telex)
    p.newWord()
    return p
  }

  func testKeptBrokenWordEditedAndRetypedIsMiss() {
    let p = processor()
    type(p, "bnaj ")
    XCTAssertTrue(p.typoMiss.isArmed, "vkey giữ nguyên `bnaj`")
    backspace(p, 4)  // dấu cách (dựng lại chữ), j, a, n
    type(p, "anj ")
    XCTAssertEqual(book().map { "\($0.raw)>\($0.word) \($0.missed)" }, ["bnaj>bạn 1"])
  }

  func testWholeWordDeletedAndRetypedIsMiss() {
    let p = processor()
    type(p, "bnaj ")
    backspace(p, 5)
    type(p, "banj ")
    XCTAssertEqual(book().first.map { "\($0.raw)>\($0.word) \($0.missed)" }, "bnaj>bạn 1")
  }

  func testNoMissWhenDeletingPastTheWordOrClicking() {
    let p = processor()
    type(p, "bnaj ")
    backspace(p, 6)
    type(p, "banj ")
    let q = processor()
    type(q, "bnaj ")
    backspace(q, 2)
    q.newWord()  // click chuột
    type(q, "banj ")
    let r = processor()
    type(r, "bnaj banj ")  // gõ tiếp, không sửa (sửa ngược nếu có chỉ ghi "đã sửa")
    XCTAssertTrue(book().allSatisfy { $0.missed == 0 }, "\(book())")
  }

  func testRestoredRawWordDeletedAndRetypedIsMiss() throws {
    // Chữ có dấu không phải âm tiết thật, chính sách "Từ lạ" mặc định trả phím thô; gõ lại
    // cách một phím.
    let candidates = [("zaanf", "daanf", "dần"), ("zaans", "daans", "dấn"), ("zoois", "toois", "tối")]
    var found: (String, String, String)?
    for c in candidates {
      let p = processor()
      for k in c.0 { p.push(char: k) }
      if case .restoreRaw = p.pendingCommitAction()?.action { found = c; break }
    }
    let (word, retype, expected) = try XCTUnwrap(found, "cần một chữ bị trả phím thô ở đầu câu")
    let p = processor()
    type(p, word + " ")
    XCTAssertTrue(p.typoMiss.isArmed)
    backspace(p, word.count + 1)
    type(p, retype + " ")
    let entry = try XCTUnwrap(book().first, "\(word) → \(expected)")
    XCTAssertEqual(entry.raw, word)
    XCTAssertEqual(entry.word, expected)
    XCTAssertEqual(entry.missed, 1)
  }

  func testUndoThenDifferentWordRecordsWrongCorrection() {
    let p = processor()
    type(p, "sinhh ")  // tự sửa → "sinh"
    backspace(p, 1)  // hoàn tác → "sinhh"
    backspace(p, 1)  // → "sinh"
    type(p, "s ")  // "sính"
    let entries = Dictionary(uniqueKeysWithValues: book().map { ("\($0.raw)>\($0.word)", $0) })
    XCTAssertEqual(entries["sinhh>sinh"]?.applied, 1)
    XCTAssertEqual(entries["sinhh>sinh"]?.undone, 1)
    XCTAssertEqual(entries["sinhh>sính"]?.missed, 1)
    XCTAssertEqual(Defaults[.typoUndoOnce], [], "không giữ phím thô: không vào danh sách hoàn tác")
  }

  func testUndoThenSameWordRecordsNothingMore() {
    let p = processor()
    type(p, "sinhh ")
    backspace(p, 2)
    type(p, " ")  // gõ lại đúng "sinh"
    XCTAssertEqual(book().map { "\($0.raw)>\($0.word) \($0.applied)/\($0.missed)/\($0.undone)" },
                   ["sinhh>sinh 1/0/0"])
  }

  func testUndoKeptRawRecordsUndone() {
    let p = processor()
    type(p, "sinhh ")
    backspace(p, 1)
    type(p, " ")  // chốt phím thô (luật C)
    XCTAssertEqual(book().map { "\($0.raw)>\($0.word) \($0.applied)/\($0.undone)" }, ["sinhh>sinh 1/1"])
  }

  func testStatisticsOffRecordsNothing() {
    Defaults[.statisticsEnabled] = false
    let p = processor()
    type(p, "bnaj ")
    XCTAssertFalse(p.typoMiss.isArmed)
    backspace(p, 5)
    type(p, "banj ")
    Defaults[.statisticsEnabled] = true
    XCTAssertTrue(book().isEmpty)
  }

  // MARK: - Tin cặp khi tự sửa

  private func trust(_ raw: String, _ word: String) {
    for _ in 0..<3 { UsageStatistics.shared.recordTypoMissed(raw: raw, word: word) }
    _ = book()  // chờ hàng đợi thống kê
  }

  private func action(_ keys: String) -> CommitAction? {
    let p = processor()
    for c in keys { p.push(char: c) }
    return p.pendingCommitAction()?.action
  }

  func testTrustedPairIsAppliedImmediately() {
    XCTAssertEqual(action("bnaj"), nil, "chưa tin: giữ nguyên")
    trust("bnaj", "bạn")
    XCTAssertEqual(action("bnaj"), .replace("bạn"))
    XCTAssertEqual(action("Bnaj"), .replace("Bạn"), "giữ chữ hoa đầu")
  }

  func testTrustedPairRespectsGates() {
    trust("bnaj", "bạn")
    trust("tooi", "tối")
    XCTAssertEqual(action("tooi"), CommitAction.none, "chữ đang gõ có thật: không đụng")

    Defaults[.typoCorrectionExceptions] = ["bnaj"]
    XCTAssertEqual(action("bnaj"), nil, "chữ không tự sửa")
    Defaults[.typoCorrectionExceptions] = []

    Defaults[.statisticsEnabled] = false
    XCTAssertEqual(action("bnaj"), nil, "tắt thống kê")
    Defaults[.statisticsEnabled] = true

    UsageStatistics.shared.recordTypoUndo(raw: "bnaj", corrected: "bạn")
    _ = book()
    XCTAssertEqual(action("bnaj"), nil, "đã bị hoàn tác")
  }

  func testTrustedPairNeverRewritesKnownEnglish() {
    trust("bank", "bánh")
    XCTAssertNotEqual(action("bank"), .replace("bánh"))
  }
}
