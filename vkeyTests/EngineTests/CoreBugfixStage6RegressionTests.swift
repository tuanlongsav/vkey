import Foundation
@testable import VKeyCore
import VKeyPhraseTable
import XCTest

@testable import vkey

/// Bộ test hồi quy đầy đủ cho cả 11 lỗi lõi `VKeyCore` & `CompactPhraseTable` (Giai đoạn 6 — B6).
final class CoreBugfixStage6RegressionTests: XCTestCase {

  private func typeKeys(
    _ str: String,
    engine: TypingMethod,
    options: EngineOptions = .default,
    instantRestore: Set<String> = [],
    isVNWord: @escaping (String) -> Bool = { _ in false }
  ) -> WordBuffer {
    var opts = options
    opts.typingMethod = engine.methodKind
    let env = TypingEnvironment(
      options: opts,
      isInstantRestoreEnglish: { instantRestore.contains($0) },
      isVietnameseWord: isVNWord
    )
    var buf = WordBuffer()
    for ch in str {
      buf.push(char: ch, engine: engine, env: env)
    }
    return buf
  }

  // MARK: - Lỗi 1: VNI không nhận nhầm phím thanh Telex (và ngược lại)

  func testVNIDoesNotApplyTelexMisplacedToneKeys() {
    XCTAssertEqual(typeKeys("thfi", engine: VNI()).transformed, "thfi")
    XCTAssertEqual(typeKeys("dsan", engine: VNI()).transformed, "dsan")
    XCTAssertEqual(typeKeys("thf", engine: VNI()).transformed, "thf")
    // Trong VNI, misplaced VNI tone digit vẫn hoạt động khi autoTypoCorrection bật
    XCTAssertEqual(typeKeys("th2i", engine: VNI()).transformed, "thì")
    // Trong Telex, phím số VNI không được coi là phím thanh gõ sớm
    XCTAssertEqual(typeKeys("th2i", engine: Telex()).transformed, "th2i")
  }

  // MARK: - Lỗi 2: Anywhere-dd chỉ chạy trong Telex, KHÔNG chạy trong VNI

  func testAnywhereDDDisabledInVNI() {
    XCTAssertEqual(typeKeys("add", engine: VNI()).transformed, "add")
    XCTAssertEqual(typeKeys("address", engine: VNI()).transformed, "address")
    XCTAssertEqual(typeKeys("vcdd", engine: VNI()).transformed, "vcdd")
    // Telex vẫn giữ nguyên anywhere-dd
    XCTAssertEqual(typeKeys("add", engine: Telex()).transformed, "ađ")
    XCTAssertEqual(typeKeys("vcdd", engine: Telex()).transformed, "vcđ")
  }

  // MARK: - Lỗi 3: "dddd" (Telex) và "ddd" (VNI) không biến thành "dđ" (giữ adddd → add)

  func testRepeatedDDoesNotProduceDWithStroke() {
    XCTAssertEqual(typeKeys("dd", engine: Telex()).transformed, "đ")
    XCTAssertEqual(typeKeys("ddd", engine: Telex()).transformed, "dd")
    XCTAssertEqual(typeKeys("dddd", engine: Telex()).transformed, "ddd")
    XCTAssertEqual(typeKeys("ddddd", engine: Telex()).transformed, "dddd")
    XCTAssertEqual(typeKeys("ddd", engine: VNI()).transformed, "ddd")
    // Giữ nguyên quyết định v6.7 cho anywhere-dd frozen
    XCTAssertEqual(typeKeys("add", engine: Telex()).transformed, "ađ")
    XCTAssertEqual(typeKeys("addd", engine: Telex()).transformed, "add")
    XCTAssertEqual(typeKeys("adddd", engine: Telex()).transformed, "add")
  }

  // MARK: - Lỗi 4: WordBuffer.pop giữ kiểu dấu cũ & trạng thái sau anywhere-dd khi quay lại từ trước

  func testWordBufferPopRestoresOldStyleToneAndAnywhereDDState() {
    let oldToneOpts = EngineOptions(newStyleTonePlacement: false, typingMethod: .Telex)
    let env = TypingEnvironment(
      options: oldToneOpts,
      isInstantRestoreEnglish: { _ in false },
      isVietnameseWord: { _ in false }
    )
    let defaultEnv = TypingEnvironment(
      options: .default,
      isInstantRestoreEnglish: { _ in false },
      isVietnameseWord: { _ in false }
    )
    let engine = TypingMethods.Telex.makeEngine()

    var buf = WordBuffer()
    // Vần mở "oa": kiểu cũ đặt dấu trên "o" ("hòa"), kiểu mới đặt trên "a" ("hoà").
    for ch in "hoaf" { buf.push(char: ch, engine: engine, env: env) }
    XCTAssertEqual(buf.transformed, "hòa")

    buf.newWord(storePrevious: true)
    XCTAssertEqual(buf.transformed, "")

    // Backspace ở buffer rỗng → khôi phục từ trước đúng kiểu dấu cũ "hòa" (không thành "hoà")
    let _ = buf.pop(engine: engine, usesNFC: true, env: env)
    XCTAssertEqual(buf.transformed, "hòa")
    XCTAssertEqual(buf.lastTransformed, "hòa")

    // Tương tự với từ có anywhere-dd ("add" → "ađ")
    var bufDD = WordBuffer()
    for ch in "add" { bufDD.push(char: ch, engine: engine, env: defaultEnv) }
    XCTAssertEqual(bufDD.transformed, "ađ")
    bufDD.newWord(storePrevious: true)
    let _ = bufDD.pop(engine: engine, usesNFC: true, env: defaultEnv)
    XCTAssertEqual(bufDD.transformed, "ađ")
    XCTAssertTrue(bufDD.stopProcessing)
    XCTAssertEqual(bufDD.ddToggleStage, 1)
    // Gõ tiếp 'd' sau khi quay lại phải toggle OFF thành "add"
    bufDD.push(char: "d", engine: engine, env: defaultEnv)
    XCTAssertEqual(bufDD.transformed, "add")
  }

  // MARK: - Lỗi 5: QuickTelex hoạt động khi allowedZWJF=false và autoTypoCorrection=false

  func testQuickTelexWorksWhenZWJFAndAutoTypoAreOff() {
    let opts = EngineOptions(
      autoTypoCorrection: false,
      allowedZWJF: false,
      quickConsonants: true,
      typingMethod: .Telex
    )
    XCTAssertEqual(typeKeys("fai", engine: Telex(), options: opts).transformed, "phai")
    XCTAssertEqual(typeKeys("jf", engine: Telex(), options: opts).transformed, "gì")
    XCTAssertEqual(typeKeys("fa", engine: Telex(), options: opts).transformed, "pha")
    // Ký tự sau không hợp lệ vẫn vào recovery thô
    XCTAssertEqual(typeKeys("fb", engine: Telex(), options: opts).transformed, "fb")
  }

  // MARK: - Lỗi 6: tuoww / tuo77 huỷ dấu móc trên "uo" nhưng giữ dduwow / d9u7o7ng2

  func testHornCancelOnUOWhilePreservingSequentialUWHorn() {
    // Vần mở "uo" không phụ âm cuối: "uơ" (huơ/tuơ); gõ đúp w/7 phải huỷ móc thành "tuow"/"tuo7".
    XCTAssertEqual(typeKeys("tuow", engine: Telex()).transformed, "tuơ")
    XCTAssertEqual(typeKeys("tuoww", engine: Telex()).transformed, "tuow")
    XCTAssertEqual(typeKeys("tuo7", engine: VNI()).transformed, "tuơ")
    XCTAssertEqual(typeKeys("tuo77", engine: VNI()).transformed, "tuo7")

    // Vẫn giữ đúng cách gõ móc rời cho u rồi o
    XCTAssertEqual(typeKeys("dduwow", engine: Telex()).transformed, "đuơ")
    XCTAssertEqual(typeKeys("dduwowngf", engine: Telex()).transformed, "đường")
    XCTAssertEqual(typeKeys("d9u7o7ng2", engine: VNI()).transformed, "đường")
    XCTAssertEqual(typeKeys("duwongw", engine: Telex()).transformed, "dương")
  }

  // MARK: - Lỗi 7: ValidVowelEndings chặn vần ghép/ba không hợp lệ

  func testValidVowelEndingsRejectsImpossibleTriphthongCodas() {
    XCTAssertEqual(typeKeys("nguooin", engine: Telex()).transformed, "nguooin")
    XCTAssertEqual(typeKeys("tieeut", engine: Telex()).transformed, "tieeut")
    XCTAssertEqual(typeKeys("hoasin", engine: Telex()).transformed, "hoasin")
    XCTAssertEqual(typeKeys("yeeut", engine: Telex()).transformed, "yeeut")
    // Các vần hợp lệ vẫn hoạt động bình thường
    XCTAssertEqual(typeKeys("coong3", engine: VNI()).transformed, "coỏng")
    XCTAssertEqual(typeKeys("xoetj", engine: Telex()).transformed, "xoẹt")
    XCTAssertEqual(typeKeys("boong", engine: VNI()).transformed, "boong")
  }

  // MARK: - Lỗi 8: wasOnlyEnglishRestored reset wordState khi khoá lại về phím thô

  func testReplayAfterEnglishRestoreResetsWordStateWhenRelocked() {
    let buf = typeKeys(
      "test",
      engine: Telex(),
      instantRestore: ["tes", "test"]
    )
    XCTAssertEqual(buf.transformed, "test")
    XCTAssertTrue(buf.stopProcessing)
    XCTAssertEqual(buf.wordState.dauThanh, DauThanh.bang, "wordState phải sạch dấu sau khi khoá lại phím thô")
    XCTAssertEqual(buf.wordState.dauMu, DauMu.khongMu)
    XCTAssertEqual(buf.wordState.originalInput, "test")
  }

  // MARK: - Lỗi 9: MacroExpander hỗ trợ phím thô VNI chứa chữ số (d9c)

  func testMacroExpanderSupportsVNIDigitRawKeys() {
    let macros = [Macro(from: "d9c", to: "được")]
    let index = MacroExpander.MacroIndex(macros: macros)

    XCTAssertEqual(
      MacroExpander.macroTarget(for: "đc", rawKeys: "d9c", endingChar: " ", macros: macros),
      "được ")
    XCTAssertEqual(
      index.macroTarget(for: "đc", rawKeys: "d9c", endingChar: " "),
      "được ")
    XCTAssertEqual(
      index.macroTarget(for: "Đc", rawKeys: "d9c", endingChar: " "),
      "Được ")
  }

  // MARK: - Lỗi 10: MacroTextFormat (BOM UTF-32, to rỗng, export trigger ';')

  func testMacroTextFormatEdgeCases() throws {
    // Từ chối BOM UTF-32 LE và UTF-32 BE
    let utf32LE = Data([0xFF, 0xFE, 0x00, 0x00, 0x61, 0x00, 0x00, 0x00])
    let utf32BE = Data([0x00, 0x00, 0xFE, 0xFF, 0x00, 0x00, 0x00, 0x61])
    XCTAssertThrowsError(try MacroTextFormat.decode(utf32LE))
    XCTAssertThrowsError(try MacroTextFormat.decode(utf32BE))

    // Parse từ chối dòng có `to` rỗng
    let parsed = MacroTextFormat.parse(text: "vn:Việt Nam\nempty:\n")
    XCTAssertEqual(parsed.macros.map(\.from), ["vn"])
    XCTAssertEqual(parsed.invalidLines, 1)

    // Export bỏ qua trigger bắt đầu bằng `;` và `to` rỗng
    let exported = MacroTextFormat.export([
      Macro(from: "vn", to: "Việt Nam"),
      Macro(from: ";semi", to: "bị bỏ vì trùng chú thích"),
      Macro(from: "empty", to: ""),
    ])
    XCTAssertEqual(exported.written, 1)
    XCTAssertEqual(exported.skipped, 2)
    let roundTripped = try MacroTextFormat.parse(exported.data)
    XCTAssertEqual(roundTripped.macros.map(\.from), ["vn"])

    // mergeSkippingDuplicates từ chối `to` rỗng
    let merged = MacroTextFormat.mergeSkippingDuplicates(
      existing: [],
      imported: [Macro(from: "ok", to: "được"), Macro(from: "bad", to: "")])
    XCTAssertEqual(merged.added, 1)
    XCTAssertEqual(merged.invalid, 1)
  }

  // MARK: - Lỗi 11: CompactPhraseTable (commit rỗng, cụm bỏ dở, mmap bảng rỗng)

  func testCompactPhraseTableBuilderAndEmptyMmapSafety() throws {
    // 11a: commit cụm rỗng không trap blob.ptr!
    var b1 = CompactPhraseTable.Builder(expectedPhrases: 4)
    b1.beginPhrase()
    b1.commitPhrase(value: 100)
    let t1 = b1.build()
    XCTAssertTrue(t1.isEmpty)
    XCTAssertNil(t1.value(forKey: ""))

    // 11b: cụm bỏ dở chưa commit/discard trước khi build() không làm hỏng cụm trước
    var b2 = CompactPhraseTable.Builder(expectedPhrases: 4)
    b2.beginPhrase()
    b2.appendWord("nha2")
    b2.appendWord("cPa3")
    b2.commitPhrase(value: 450)
    b2.beginPhrase()
    b2.appendWord("rac0")  // bỏ dở, không gọi commitPhrase hay discardPhrase
    let t2 = b2.build()
    XCTAssertEqual(t2.phraseCount, 1)
    XCTAssertEqual(t2.value(forKey: "nha2 cPa3"), 450)
    XCTAssertNil(t2.value(forKey: "nha2 cPa3rac0"))

    // 11c: mmap bảng rỗng không vượt biên bindMemory
    let dir = FileManager.default.temporaryDirectory
      .appendingPathComponent("vkey-cpt-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let binURL = dir.appendingPathComponent("empty.bin")
    let data = CompactPhraseTable.empty.serialized(
      sourceBytes: 0, sourceSHA256: [UInt8](repeating: 0, count: 32))
    try data.write(to: binURL, options: .atomic)

    let mapped = try XCTUnwrap(CompactPhraseTable(mappingFile: binURL, expectedSourceBytes: 0))
    XCTAssertTrue(mapped.isMapped)
    XCTAssertTrue(mapped.isEmpty)
    XCTAssertNil(mapped.value(forKey: "nha2 cPa3"))
    XCTAssertFalse(mapped.containsPrefix("nha2"))
  }
}
