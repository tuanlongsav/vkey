import Defaults
import XCTest

@testable import VKeyCore
@testable import vkey

/// Bộ đo phải tất định dù tiến trình KHÁC ghi cùng miền `UserDefaults`: mọi bản build test
/// (mọi worktree, mọi lượt `xcodebuild test` chạy song song, cả bản Debug đang mở) dùng chung
/// miền `dev.longht.vkey.dev`. Một test khác bật/tắt `allowed-zwjf` giữa lúc bộ đo đang chạy
/// từng làm đổi kết quả vài ca (đọc qua cfprefsd + KVO → `DefaultsDerivedCache`). Ghi vào
/// miền bền của chính tiến trình này mô phỏng đúng lần ghi đó (cùng đích, cùng KVO). Không
/// gắn cờ `VKEY_MEASURE`: chạy trong bộ test thường.
final class MeasurementDefaultsIsolationTests: XCTestCase {
  private let ud = UserDefaults.standard

  func testPersistentWriteDuringMeasurementDoesNotChangeTypingSettings() {
    let argsBefore = ud.volatileDomain(forName: UserDefaults.argumentDomain)
    let persisted = DefaultsSnapshot(
      .allowedZWJF, .adjacentKeyCorrection, .quickConsonants, .statisticsEnabled, .restorePolicy, .macros,
      .appSendingModes)
    defer { persisted.restore() }

    let pins = MeasurementTyping.applyMeasurementDefaults()
    XCTAssertTrue(EngineOptions.currentFromDefaults.allowedZWJF)
    XCTAssertTrue(TypoCorrector.Lookup.current.adjacentKeyCorrection)
    XCTAssertEqual(telex("faatj"), "fật")
    // Mọi khoá đều tuần tự hoá được (kể cả enum, mảng Codable, từ điển) và nằm trong miền tạm.
    let arguments = ud.volatileDomain(forName: UserDefaults.argumentDomain)
    for name in [
      "allowed-zwjf", "restore-policy", "unknown-syllable-policy", "typing-method", "macros",
      "app-sending-modes", "typo-correction-exceptions", "adjacent-key-correction",
    ] {
      XCTAssertTrue(pins.pinnedKeyNames.contains(name), name)
      XCTAssertNotNil(arguments[name], name)
    }

    // "Tiến trình khác" đổi cài đặt giữa lượt đo.
    Defaults[.allowedZWJF] = false
    Defaults[.adjacentKeyCorrection] = false
    Defaults[.quickConsonants] = true
    Defaults[.statisticsEnabled] = true
    Defaults[.restorePolicy] = .englishFirst
    Defaults[.macros] = [Macro(from: "vn", to: "Việt Nam")]
    Defaults[.appSendingModes] = ["com.example.x": .stepByStep]

    XCTAssertTrue(EngineOptions.currentFromDefaults.allowedZWJF, "allowed-zwjf phải giữ giá trị đã ghim")
    XCTAssertFalse(EngineOptions.currentFromDefaults.quickConsonants, "quick-consonants phải giữ mặc định")
    XCTAssertTrue(TypoCorrector.Lookup.current.adjacentKeyCorrection, "adjacent-key-correction phải giữ mặc định")
    XCTAssertFalse(Defaults[.statisticsEnabled], "thống kê phải giữ tắt")
    XCTAssertEqual(Defaults[.restorePolicy], .vietnameseFirst)
    XCTAssertEqual(Defaults[.macros], [])
    XCTAssertEqual(Defaults[.appSendingModes], [:])
    XCTAssertEqual(telex("faatj"), "fật")

    pins.restore()
    XCTAssertFalse(EngineOptions.currentFromDefaults.allowedZWJF, "gỡ ghim: lại đọc miền bền")
    XCTAssertEqual(
      ud.volatileDomain(forName: UserDefaults.argumentDomain) as NSDictionary, argsBefore as NSDictionary,
      "gỡ ghim phải trả miền tham số về như cũ")
  }

  /// Bộ đo không được ghi vào miền dùng chung (sẽ làm lệch lượt test của tiến trình khác).
  func testMeasurementDefaultsDoNotWriteSharedDomain() {
    let persisted = DefaultsSnapshot(.statisticsEnabled, .macroEnabled)
    defer { persisted.restore() }
    Defaults[.statisticsEnabled] = true
    Defaults[.macroEnabled] = true

    let pins = MeasurementTyping.applyMeasurementDefaults()
    defer { pins.restore() }
    XCTAssertFalse(Defaults[.statisticsEnabled])
    XCTAssertFalse(Defaults[.macroEnabled])
    let domain = ud.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]
    XCTAssertEqual(domain["statistics-enabled"] as? Bool, true)
    XCTAssertEqual(domain["macro-enabled"] as? Bool, true)
  }
}
