import Foundation
import VKeyCore
import XCTest

@testable import vkey

/// Unit test cho các service và helper tách ra ở Giai đoạn 4 (A6):
/// `MacroImportExportService`, `MacroShortcutGenerator`, `PersonalDictionaryService` (đường editor),
/// `InputStatusFormatting`, `AutocorrectDictionary` giải phóng `loader`, và `PersonalDictionary.isDenied`.
final class MacroServicesTests: XCTestCase {

  // MARK: - MacroImportExportService

  func testImportJSONMergesAndReportsDuplicates() throws {
    let existing = [Macro(from: "dc", to: "được")]
    let incoming = [
      Macro(from: "dc", to: "được"),
      Macro(from: "ko", to: "không"),
      Macro(from: "", to: "rỗng"),
    ]
    let data = try JSONEncoder().encode(incoming)
    let outcome = MacroImportExportService.importData(data, isJSON: true, into: existing)

    XCTAssertEqual(outcome.added, 1)
    XCTAssertEqual(outcome.duplicates, 1)
    XCTAssertEqual(outcome.invalid, 1)
    XCTAssertEqual(outcome.updatedMacros?.map(\.from), ["dc", "ko"])
    XCTAssertEqual(
      outcome.statusMessage,
      "Đã thêm 1 macro, bỏ qua 1 mục trùng, bỏ qua 1 mục không hợp lệ.")
  }

  func testImportTextUniKeyAndExportRoundTrip() throws {
    let tmpDir = FileManager.default.temporaryDirectory
      .appendingPathComponent("vkey-macro-test-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmpDir) }

    let fileURL = tmpDir.appendingPathComponent("export.txt")
    let source = [
      Macro(from: "hn", to: "Hà Nội"),
      Macro(from: "hcm", to: "Hồ Chí Minh"),
      Macro(from: "bad:key", to: "bị bỏ"),
    ]
    let exportStatus = MacroImportExportService.exportText(source, to: fileURL)
    XCTAssertEqual(
      exportStatus,
      "Đã xuất 2 macro dạng UniKey/OpenKey, bỏ 1 macro có dấu : hoặc xuống dòng.")

    let outcome = MacroImportExportService.importFile(
      at: fileURL, into: [Macro(from: "hn", to: "Hà Nội")])
    XCTAssertEqual(outcome.added, 1)
    XCTAssertEqual(outcome.duplicates, 1)
    XCTAssertEqual(outcome.updatedMacros?.map(\.from), ["hn", "hcm"])
    XCTAssertEqual(outcome.statusMessage, "Đã thêm 1 macro, bỏ qua 1 mục trùng.")
  }

  func testImportTextRejectsLegacyVIQR() {
    let viqr = Data("#DO NOT DELETE THIS LINE*** version=0 ***\nvn:Vie^.t Nam\n".utf8)
    let outcome = MacroImportExportService.importData(viqr, isJSON: false, into: [])
    XCTAssertNil(outcome.updatedMacros)
    XCTAssertEqual(
      outcome.statusMessage,
      "Tệp dùng mã VIQR. Hãy xuất lại macro ở dạng Unicode UTF-8 rồi nhập lại.")
  }

  func testImportTextRejectsUnreadableEncoding() {
    let invalidUTF8 = Data([0x80, 0x81, 0x82, 0xFF])
    let outcome = MacroImportExportService.importData(invalidUTF8, isJSON: false, into: [])
    XCTAssertNil(outcome.updatedMacros)
    XCTAssertEqual(outcome.statusMessage, "Lỗi nhập: tệp không phải UTF-8 hoặc UTF-16.")
  }

  func testJSONExportStatusFormatting() {
    let url = URL(fileURLWithPath: "/tmp/vkey-macros.json")
    XCTAssertEqual(
      MacroImportExportService.jsonExportStatus(count: 3, result: .success(url)),
      "Đã xuất 3 macro.")
    let err = NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "disk full"])
    XCTAssertEqual(
      MacroImportExportService.jsonExportStatus(count: 3, result: .failure(err)),
      "Lỗi xuất: disk full")
  }

  // MARK: - MacroShortcutGenerator

  func testUniqueShortcutGeneratesInitialsAndAvoidsCollisions() {
    var taken: Set<String> = ["hn"]
    XCTAssertEqual(MacroShortcutGenerator.uniqueShortcut(for: "Hà Nội", taken: &taken), "hn1")
    XCTAssertEqual(MacroShortcutGenerator.uniqueShortcut(for: "Hải Nam", taken: &taken), "hn2")
    XCTAssertEqual(
      MacroShortcutGenerator.uniqueShortcut(
        for: "Cộng hòa xã hội chủ nghĩa Việt Nam", taken: &taken),
      "chxhc")
    XCTAssertEqual(MacroShortcutGenerator.uniqueShortcut(for: "   ", taken: &taken), "")
  }

  func testGenerateSuggestionsFiltersExistingAndRespectsTakenShortcuts() {
    let existing = [
      Macro(from: "vn", to: "Việt Nam"),
      Macro(from: "hn", to: "hôm nay"),
    ]
    let suggestions = MacroShortcutGenerator.generateSuggestions(
      phrases: [
        WordCount(word: "việt nam", count: 30),  // trùng existing.to (case-insensitive)
        WordCount(word: "Hà Nội", count: 25),    // đụng shortcut "hn" → "hn1"
      ],
      words: [
        WordCount(word: "kiểm toán", count: 15),
      ],
      existingMacros: existing
    )

    XCTAssertEqual(suggestions.map(\.word), ["Hà Nội", "kiểm toán"])
    XCTAssertEqual(suggestions.map(\.from), ["hn1", "kt"])
    XCTAssertEqual(suggestions.map(\.count), [25, 15])
  }

  func testMakeMacroTrimsAndRejectsDuplicatesOrBlank() {
    let existing = [Macro(from: "dc", to: "được")]
    XCTAssertNil(MacroShortcutGenerator.makeMacro(from: "   ", word: "gì", existingMacros: existing))
    XCTAssertNil(MacroShortcutGenerator.makeMacro(from: " dc ", word: "được", existingMacros: existing))
    let created = MacroShortcutGenerator.makeMacro(from: " ko ", word: "không", existingMacros: existing)
    XCTAssertEqual(created?.from, "ko")
    XCTAssertEqual(created?.to, "không")
  }

  // MARK: - PersonalDictionaryService (Editor Helpers)

  func testParseDelimitedWordsAndNormalizeEditorWord() {
    XCTAssertEqual(PersonalDictionaryService.normalizeEditorWord("  Zalo \n"), "zalo")
    let parsed = PersonalDictionaryService.parseDelimitedWords("  Zalo, Slack \n\nCursor,  ,vkey\r\n")
    XCTAssertEqual(parsed, ["zalo", "slack", "cursor", "vkey"])

    let merged = PersonalDictionaryService.merge(parsed, into: ["zalo"])
    XCTAssertEqual(merged.list, ["zalo", "slack", "cursor", "vkey"])
    XCTAssertEqual(merged.result.added, ["slack", "cursor", "vkey"])
    XCTAssertEqual(merged.result.alreadyPresent, 1)
  }

  // MARK: - InputStatusFormatting

  func testInputStatusFormattingMatchesHUDAndMenuBar() {
    XCTAssertEqual(
      InputStatusFormatting.hudSubtitle(
        isEnabled: true, typingMethod: .Telex, newStyleTonePlacement: true),
      "Telex · Kiểu mới")
    XCTAssertEqual(
      InputStatusFormatting.hudSubtitle(
        isEnabled: true, typingMethod: .VNI, newStyleTonePlacement: false),
      "VNI · Kiểu cũ")
    XCTAssertEqual(
      InputStatusFormatting.hudSubtitle(
        isEnabled: false, typingMethod: .Telex, newStyleTonePlacement: true),
      "vkey tạm tắt")

    XCTAssertEqual(
      InputStatusFormatting.menuSubtitle(
        isEnabled: false, remoteDesktopStandAside: false,
        typingMethod: .Telex, newStyleTonePlacement: true),
      "Bộ gõ tạm tắt")
    XCTAssertEqual(
      InputStatusFormatting.menuSubtitle(
        isEnabled: true, remoteDesktopStandAside: true,
        typingMethod: .Telex, newStyleTonePlacement: true),
      "Đứng ngoài · máy kia lo việc gõ")
  }

  // MARK: - AutocorrectDictionary loader release & PersonalDictionary.isDenied

  func testAutocorrectDictionaryReleasesLoaderClosureAfterWarmUp() {
    final class Token {}
    weak var weakToken: Token?
    let dict: AutocorrectDictionary = {
      let token = Token()
      weakToken = token
      func readSyllables(_ t: Token) -> String {
        _ = t
        return "nhà\t500\n"
      }
      return AutocorrectDictionary(syllableTSV: readSyllables(token), phraseText: "")
    }()

    XCTAssertNotNil(weakToken, "Trước khi nạp, closure loader vẫn giữ token")
    dict.warmUp()
    XCTAssertEqual(dict.frequency("nhà"), 500)
    XCTAssertNil(weakToken, "Sau khi warmUp(), loader phải được gán nil để giải phóng bộ nhớ")
  }

  func testPersonalDictionaryIsDeniedMatchesDirectAndCanonicalToneStyle() {
    let deny: Set<String> = ["khỏe", "zalo"]
    let denyCanonical = Set(deny.compactMap { VietnameseSyllableKey.canonicalKey($0) })
    let personal = LexiconManager.PersonalDictionary(
      allow: [], deny: deny, denyCanonical: denyCanonical, keep: [])

    XCTAssertTrue(personal.isDenied("zalo"))
    XCTAssertTrue(personal.isDenied("khỏe"))
    XCTAssertTrue(personal.isDenied("khoẻ"), "Cùng khoá chuẩn khác vị trí dấu phải bị chặn")
    XCTAssertFalse(personal.isDenied("nhà"))
  }
}
