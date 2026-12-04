import Defaults
import XCTest

@testable import VKeyCore
@testable import vkey

/// 6.0 GĐ3.4: lệnh `vkey://` + App Intents.
final class AppCommandTests: XCTestCase {
  func testURLParsing() {
    XCTAssertEqual(AppCommand(url: URL(string: "vkey://toggle")!), .toggleVietnamese)
    XCTAssertEqual(AppCommand(url: URL(string: "VKEY://Telex")!), .setTypingMethod(.Telex))
    XCTAssertEqual(AppCommand(url: URL(string: "vkey://vni/")!), .setTypingMethod(.VNI))
    XCTAssertEqual(AppCommand(url: URL(string: "vkey:settings")!), .openSettings)
    XCTAssertNil(AppCommand(url: URL(string: "vkey://stats")!), "không có lệnh đọc dữ liệu")
    XCTAssertNil(AppCommand(url: URL(string: "vkey://")!))
    XCTAssertNil(AppCommand(url: URL(string: "https://toggle")!))
  }

  func testURLSchemeSwitchDefaultsOff() {
    let snapshot = DefaultsSnapshot(.urlSchemeEnabled)
    defer { snapshot.restore() }
    Defaults.reset(.urlSchemeEnabled)
    XCTAssertFalse(Defaults[.urlSchemeEnabled])
  }

  func testURLNeedsSwitch() {
    let url = URL(string: "vkey://vni")!
    XCTAssertEqual(AppCommandCenter.resolve(url: url, enabled: false), .disabled)
    XCTAssertEqual(AppCommandCenter.resolve(url: url, enabled: true), .run(.setTypingMethod(.VNI)))
    XCTAssertEqual(
      AppCommandCenter.resolve(url: URL(string: "vkey://xoa")!, enabled: true), .unsupported)
  }

  @MainActor
  func testPerformChangesState() {
    let snapshot = DefaultsSnapshot(.typingMethod)
    defer {
      snapshot.restore()
      AppCommandCenter.appState = nil
    }
    let appState = AppState()
    AppCommandCenter.appState = appState
    appState.setTypingMethod(method: .Telex)
    AppCommandCenter.perform(.setTypingMethod(.VNI))
    XCTAssertEqual(appState.typingMethod, .VNI)
    AppCommandCenter.perform(.setTypingMethod(.Telex))
    XCTAssertEqual(appState.typingMethod, .Telex)
  }

  @MainActor
  func testIntentsPerformWithoutURLSwitch() async throws {
    let snapshot = DefaultsSnapshot(.urlSchemeEnabled, .typingMethod)
    defer {
      snapshot.restore()
      AppCommandCenter.appState = nil
    }
    Defaults[.urlSchemeEnabled] = false
    let appState = AppState()
    AppCommandCenter.appState = appState
    appState.setTypingMethod(method: .Telex)
    let intent = SetTypingMethodIntent()
    intent.method = .vni
    _ = try await intent.perform()
    XCTAssertEqual(appState.typingMethod, .VNI)
  }

  @MainActor
  func testToggleIntentKeepsManualModeForFocusedApp() async throws {
    let previousState = AppCommandCenter.appState
    let snapshot = DefaultsSnapshot(.lastUserEnabled)
    defer {
      AppCommandCenter.appState = previousState
      snapshot.restore()
    }
    let appState = AppState()
    AppCommandCenter.appState = appState
    appState.inputProcessor.changeActiveApp("com.apple.TextEdit")
    let wasEnabled = appState.enabled

    _ = try await ToggleVietnameseIntent().perform()

    XCTAssertEqual(appState.enabled, !wasEnabled)
    XCTAssertEqual(appState.manualModeBundleId, "com.apple.TextEdit")
  }

  /// Việt/Anh người dùng tự chọn được nhớ qua lần mở app sau (`setupTrustedSession` đọc lại).
  @MainActor
  func testUserToggleIsRememberedForNextLaunch() {
    let snapshot = DefaultsSnapshot(.lastUserEnabled)
    defer { snapshot.restore() }
    Defaults.reset(.lastUserEnabled)
    XCTAssertTrue(Defaults[.lastUserEnabled], "lần đầu mở app: bật tiếng Việt")
    let appState = AppState()
    appState.setEnabledByUser(false)
    XCTAssertFalse(Defaults[.lastUserEnabled])
    appState.setEnabled(set: true)  // đổi theo app / Smart Switch: không ghi
    XCTAssertFalse(Defaults[.lastUserEnabled])
    appState.setEnabledByUser(true)
    XCTAssertTrue(Defaults[.lastUserEnabled])
  }

  @MainActor
  func testOpenSettingsIntentNotifiesTheSettingsUI() async throws {
    let requested = expectation(forNotification: .vkeyOpenSettingsRequested, object: nil)
    _ = try await OpenSettingsIntent().perform()
    await fulfillment(of: [requested], timeout: 1)
  }

  func testInfoPlistDeclaresScheme() throws {
    let url = vkeyRepoRootURL().appendingPathComponent("vkey/Info.plist")
    let plist = try XCTUnwrap(NSDictionary(contentsOf: url))
    let types = try XCTUnwrap(plist["CFBundleURLTypes"] as? [[String: Any]])
    XCTAssertTrue(types.contains { ($0["CFBundleURLSchemes"] as? [String])?.contains("vkey") == true })
  }
}
