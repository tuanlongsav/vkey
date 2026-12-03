import XCTest

@testable import VKeyCore

/// 6.0 GĐ3.3: tệp macro dạng UniKey / OpenKey.
final class MacroTextFormatTests: XCTestCase {
  private func pairs(_ r: MacroTextFormat.ParseResult) -> [[String]] {
    r.macros.map { [$0.from, $0.to] }
  }

  /// Tệp UniKey bản Linux (`writeHeader` không `;`, không BOM).
  func testUniKeyLinuxFile() throws {
    let text = "DO NOT DELETE THIS LINE*** version=1 ***\nvn:Việt Nam\nhn:Hà Nội\ntg:giờ: 9:00"
    let r = MacroTextFormat.parse(text: text)
    XCTAssertEqual(pairs(r), [["vn", "Việt Nam"], ["hn", "Hà Nội"], ["tg", "giờ: 9:00"]])
    XCTAssertEqual(r.skippedLines, 0)
    XCTAssertFalse(r.isLegacyVIQR)
  }

  /// Bản Windows: BOM UTF-8 + `;` trước tiêu đề, CRLF.
  func testUniKeyWindowsFileWithBOMAndCRLF() throws {
    var data = Data([0xEF, 0xBB, 0xBF])
    data.append(Data(";DO NOT DELETE THIS LINE*** version=1 ***\r\nvn:Việt Nam\r\nks:kính gửi\r\n".utf8))
    let r = try MacroTextFormat.parse(data)
    XCTAssertEqual(pairs(r), [["vn", "Việt Nam"], ["ks", "kính gửi"]])
  }

  func testOpenKeyFile() throws {
    let text = ";Compatible OpenKey Macro Data file for UniKey*** version=1 ***\nbt:bình thường\n"
    XCTAssertEqual(pairs(MacroTextFormat.parse(text: text)), [["bt", "bình thường"]])
  }

  func testUTF16BOMs() throws {
    let text = "vn:Việt Nam\n"
    var le = Data([0xFF, 0xFE]); le.append(text.data(using: .utf16LittleEndian)!)
    var be = Data([0xFE, 0xFF]); be.append(text.data(using: .utf16BigEndian)!)
    XCTAssertEqual(pairs(try MacroTextFormat.parse(le)), [["vn", "Việt Nam"]])
    XCTAssertEqual(pairs(try MacroTextFormat.parse(be)), [["vn", "Việt Nam"]])
  }

  func testCommentsBlankLinesInvalidAndDuplicates() {
    let text = "vn:Việt Nam\n\n; chú thích:không phải macro\n   \nkhongcohaicham\n:rỗng\nVN:trùng\n sp : số phận"
    let r = MacroTextFormat.parse(text: text)
    XCTAssertEqual(pairs(r), [["vn", "Việt Nam"], ["sp", " số phận"]])
    XCTAssertEqual(r.skippedLines, 3, "không có `:`, phần tắt rỗng, trùng")
    XCTAssertEqual(r.invalidLines, 2)
    XCTAssertEqual(r.duplicateLines, 1)
  }

  func testNoHeaderStillParses() {
    XCTAssertEqual(pairs(MacroTextFormat.parse(text: "a:b")), [["a", "b"]])
  }

  func testVersionMarkerInFirstMacroValueIsNotAHeader() {
    let text = "template:Example *** version=2 ***\nvn:Việt Nam"
    let parsed = MacroTextFormat.parse(text: text)
    XCTAssertFalse(parsed.isLegacyVIQR)
    XCTAssertEqual(pairs(parsed), [["template", "Example *** version=2 ***"], ["vn", "Việt Nam"]])
  }

  func testLegacyVIQRHeaderFlagged() {
    let r = MacroTextFormat.parse(text: "DO NOT DELETE THIS LINE*** version=0 ***\nvn:Vie^.t")
    XCTAssertTrue(r.isLegacyVIQR)
    XCTAssertEqual(r.macros.count, 1)
  }

  func testInvalidUTF8Throws() {
    XCTAssertThrowsError(try MacroTextFormat.parse(Data([0x76, 0x6E, 0x3A, 0xC3, 0x28])))
  }

  func testExportRoundTripsAndIsReadableByBothReaders() throws {
    let macros = [
      Macro(from: "vn", to: "Việt Nam"), Macro(from: "tg", to: "giờ: 9:00"),
      Macro(from: "a:b", to: "x"), Macro(from: "", to: "y"), Macro(from: "nl", to: "hai\ndòng"),
    ]
    let out = MacroTextFormat.export(macros)
    XCTAssertEqual(out.written, 2)
    XCTAssertEqual(out.skipped, 3)
    XCTAssertEqual([UInt8](out.data.prefix(3)), [0xEF, 0xBB, 0xBF])
    let text = try MacroTextFormat.decode(out.data)
    XCTAssertEqual(text, MacroTextFormat.header + "\nvn:Việt Nam\ntg:giờ: 9:00\n")
    XCTAssertEqual(MacroTextFormat.headerVersion(Substring(MacroTextFormat.header)), 1)
    XCTAssertEqual(pairs(try MacroTextFormat.parse(out.data)), [["vn", "Việt Nam"], ["tg", "giờ: 9:00"]])
  }

  func testMergeSkipsDuplicatesCaseInsensitive() {
    let existing = [Macro(from: "VN", to: "cũ")]
    let imported = [Macro(from: "vn", to: "mới"), Macro(from: "hn", to: "Hà Nội"), Macro(from: "", to: "x")]
    let merged = MacroTextFormat.mergeSkippingDuplicates(existing: existing, imported: imported)
    XCTAssertEqual(merged.added, 1)
    XCTAssertEqual(merged.duplicates, 1)
    XCTAssertEqual(merged.invalid, 1)
    XCTAssertEqual(merged.macros.map { [$0.from, $0.to] }, [["VN", "cũ"], ["hn", "Hà Nội"]])
  }
}
