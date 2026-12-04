import Defaults
import XCTest

@testable import vkey

/// 6.2: menu Dịch vụ › "vkey: Thêm vào từ điển cá nhân".
final class PersonalDictionaryServiceTests: XCTestCase {
  func testWordsFromSelectionSplitsTrimsAndDedupes() {
    XCTAssertEqual(
      PersonalDictionaryService.words(fromSelection: "  Krông Pắc, krông\n(Zalo)! 2026 e-mail "),
      ["krông", "pắc", "zalo"])
  }

  func testWordsAreNFC() {
    let nfd = "Tie\u{0302}\u{0301}ng"  // "Tiếng" dạng NFD
    XCTAssertEqual(PersonalDictionaryService.words(fromSelection: nfd), ["tiếng"])
  }

  func testMergeKeepsExistingAndCountsDuplicates() {
    let merged = PersonalDictionaryService.merge(["zalo", "krông", "zalo"], into: ["krông"])
    XCTAssertEqual(merged.list, ["krông", "zalo"])
    XCTAssertEqual(merged.result, .init(added: ["zalo"], alreadyPresent: 2))
  }

  func testAddSelectionWritesAllowList() {
    let snapshot = DefaultsSnapshot(.userAllowWords)
    defer { snapshot.restore() }
    Defaults[.userAllowWords] = ["krông"]
    let result = PersonalDictionaryService.addSelection("Krông Zalo")
    XCTAssertEqual(result, .init(added: ["zalo"], alreadyPresent: 1))
    XCTAssertEqual(Defaults[.userAllowWords], ["krông", "zalo"])
    XCTAssertTrue(LexiconManager.shared.personalDictionary().allow.contains("zalo"))
  }

  func testAddSelectionRejectsEmptyOrHugeSelection() {
    let snapshot = DefaultsSnapshot(.userAllowWords)
    defer { snapshot.restore() }
    Defaults[.userAllowWords] = []
    XCTAssertNil(PersonalDictionaryService.addSelection("123 — !!"))
    let letters = Array("abcdefghijklmnopqrstuvwxyz")
    let page = (0..<60).map { "tu" + String(letters[$0 / 26]) + String(letters[$0 % 26]) }
    XCTAssertEqual(Set(page).count, 60)
    XCTAssertNil(PersonalDictionaryService.addSelection(page.joined(separator: " ")))
    XCTAssertEqual(Defaults[.userAllowWords], [])
  }

  @MainActor
  func testInfoPlistDeclaresServiceMatchingSelector() throws {
    let url = vkeyRepoRootURL().appendingPathComponent("vkey/Info.plist")
    let plist = try XCTUnwrap(NSDictionary(contentsOf: url))
    let services = try XCTUnwrap(plist["NSServices"] as? [[String: Any]])
    let service = try XCTUnwrap(services.first { $0["NSMessage"] as? String == "addToPersonalDictionary" })
    XCTAssertTrue(VKServicesProvider.shared.responds(
      to: NSSelectorFromString("addToPersonalDictionary:userData:error:")))
    XCTAssertEqual(service["NSPortName"] as? String, "vkey")
  }
}
