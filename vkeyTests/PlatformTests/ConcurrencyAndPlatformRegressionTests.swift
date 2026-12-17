import Defaults
import Foundation
import SwiftUI
import VKeyCore
import XCTest

@testable import vkey

/// Test hồi quy cho Giai đoạn 5b (B4 Concurrency/nhất quán Lexicon/AppState &
/// B5 Race/lỗi Platform/HUD).
final class ConcurrencyAndPlatformRegressionTests: XCTestCase {

  // MARK: - B4: Personal deny / NFC / Serial reload

  func testUserDenyWordsAppliesToRealSyllableInstantRestoreAndTopWord() {
    let snap = DefaultsSnapshot(.personalDictionaryEnabled, .userAllowWords, .userDenyWords)
    defer { snap.restore() }

    Defaults[.personalDictionaryEnabled] = true
    Defaults[.userAllowWords] = ["off", "krông"]
    Defaults[.userDenyWords] = ["khỏe", "off", "krông"]

    let lexicon = LexiconManager.shared
    XCTAssertFalse(
      lexicon.isRealSyllable("khoẻ"),
      "denyCanonical của 'khỏe' phải chặn cả 'khoẻ' ở isRealSyllable")
    XCTAssertFalse(
      lexicon.canReachSyllable("krông"),
      "personal.syllableIndex phải loại mục deny nên không thể đạt tới từ cá nhân bị chặn")
    XCTAssertFalse(
      lexicon.isInstantRestoreEnglish("off"),
      "userDenyWords phải thắng cả userAllowWords và bảng embedded ở isInstantRestoreEnglish")
    XCTAssertFalse(
      UsageStatistics.isCleanTopWord("khoẻ", category: .vietnamese),
      "isCleanTopWord phải tôn trọng denyCanonical")
  }

  func testShouldApplyLegacyRestoreHandlesNFDTransformed() {
    let nfdO = "o\u{0300}"  // "ò" ở dạng NFD
    XCTAssertTrue(
      LexiconManager.shared.shouldApplyLegacyRestore(transformed: nfdO, rawInput: "of"),
      "chuỗi NFD phải khớp legacyRestorePairs sau chuẩn hoá NFC")
  }

  func testRemoveEntriesAndTypoLogKeyNormalizeNFD() throws {
    let dir = FileManager.default.temporaryDirectory
      .appendingPathComponent("vkey-b4-nfc-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let stats = UsageStatistics(storageDir: dir, isSecureInput: { false })
    _ = stats.restoreFromBackup([
      WeekBucket(
        weekId: WeekId.current(),
        wordsTotal: 5,
        vnWordCounts: ["tiếng": 5],
        vnKeepStreak: ["tiếng": 5]
      ),
    ], replace: true)

    let exp = expectation(description: "removeFromCurrentWeek NFD")
    let nfdTieng = "tie\u{0302}\u{0301}ng"
    stats.removeFromCurrentWeek(word: nfdTieng, category: .vietnamese) {
      exp.fulfill()
    }
    wait(for: [exp], timeout: 3.0)
    XCTAssertFalse(stats.currentWeekSummary().topVietnameseWords.contains { $0.word == "tiếng" })

    var bucket = WeekBucket(weekId: WeekId.current(), vnPhraseCounts2: ["hà nội": 4])
    PhraseTracker.removePhrase("Ha\u{0300} No\u{0302}\u{0323}i", kind: .vietnamese, from: &bucket)
    XCTAssertNil(bucket.vnPhraseCounts2["hà nội"])

    XCTAssertEqual(
      UsageStatistics.typoLogKey(raw: "NHAF", corrected: "nha\u{0300}"),
      "nhaf\tnhà")
  }

  func testLexiconManagerSerialReloadKeepsLatestPackage() throws {
    let dir = FileManager.default.temporaryDirectory
      .appendingPathComponent("vkey-b4-lex-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let pkgURL = dir.appendingPathComponent("lexicon-update.json")
    let manager = LexiconManager(updatePackageURL: pkgURL)
    let baseVer = EmbeddedLexiconData.version

    let pkg1 = """
    {"version": \(baseVer + 1), "vietnamese": ["nhà"], "english": ["swift"], "keep": ["vkey"]}
    """
    let pkg2 = """
    {"version": \(baseVer + 2), "vietnamese": ["cửa"], "english": ["xcode"], "keep": ["vkey"]}
    """
    try manager.setUpdatePackageData(Data(pkg1.utf8))
    try manager.setUpdatePackageData(Data(pkg2.utf8))

    XCTAssertEqual(manager.snapshotVersions().vn, baseVer + 2)
    XCTAssertTrue(manager.isBaseVietnameseWord("cửa"))
  }

  // MARK: - B4: AppState Smart Switch × Non-Latin IME

  func testSmartSwitchDoesNotEnableVietnameseDuringNonLatinIME() {
    let snap = DefaultsSnapshot(
      .nonLatinIMEAutoDisable, .smartSwitchEnabled, .appSmartSwitchConfigs)
    defer { snap.restore() }

    Defaults[.nonLatinIMEAutoDisable] = true
    Defaults[.smartSwitchEnabled] = true
    Defaults[.appSmartSwitchConfigs] = [
      "com.example.Notes": AppSmartSwitchConfig(state: .vietnameseMode, source: .user),
    ]

    let state = AppState()
    state.setEnabledWithoutPersist(true)

    state.handleInputSourceCategoryChange(.nonLatin)
    XCTAssertTrue(state.nonLatinIMEActive)
    XCTAssertFalse(state.enabled)

    state.applySmartSwitchIfNeeded(forCanonicalBundle: "com.example.Notes")
    XCTAssertFalse(
      state.enabled,
      "Smart Switch không được bật tiếng Việt khi đang dùng bộ gõ ngoài Latin")

    state.handleInputSourceCategoryChange(.latin)
    XCTAssertFalse(state.nonLatinIMEActive)
    XCTAssertTrue(
      state.enabled,
      "khi quay về bộ gõ Latin phải khôi phục đúng chế độ tiếng Việt của app")
  }

  // MARK: - B5: FocusContextTracker generation counter

  func testFocusContextTrackerDiscardsStaleBackgroundRefresh() {
    let enteredBg = expectation(description: "background snapshot entered")
    let releaseBg = DispatchSemaphore(value: 0)

    let tracker = FocusContextTracker(snapshotProvider: { _ in
      enteredBg.fulfill()
      releaseBg.wait()
      return Focused.FocusSnapshot(bundleId: "com.stale.App", fieldKind: .webContent)
    })

    tracker.refreshAsync()
    wait(for: [enteredBg], timeout: 2.0)

    // Focus mới đã chuyển sang Notes trong lúc AX nền còn đang treo.
    tracker.noteFocusedBundleId("com.apple.Notes")
    releaseBg.signal()

    // Đợi các block đang chờ trên main queue chạy xong.
    let drained = expectation(description: "main queue drained")
    DispatchQueue.global().asyncAfter(deadline: .now() + 0.15) {
      DispatchQueue.main.async { drained.fulfill() }
    }
    wait(for: [drained], timeout: 2.0)

    XCTAssertEqual(
      tracker.currentFocusedBundleId, "com.apple.Notes",
      "kết quả AX nền cũ không được phép ghi đè focus mới hơn")
  }

  // MARK: - B5: FloatingHUDPanel generation token

  @MainActor
  func testFloatingHUDPanelGenerationInvalidatesStaleHide() {
    let panel = FloatingHUDPanel<Text>()
    panel.present(
      rootView: Text("VI"),
      contentSize: CGSize(width: 120, height: 48),
      yOffset: -120,
      autoHideAfter: 5.0,
      fadeOutDuration: 0.2
    )
    let gen1 = panel.presentationGeneration
    XCTAssertTrue(panel.shouldApplyHide(forGeneration: gen1))

    panel.present(
      rootView: Text("EN"),
      contentSize: CGSize(width: 120, height: 48),
      yOffset: -120,
      autoHideAfter: 5.0,
      fadeOutDuration: 0.2
    )
    let gen2 = panel.presentationGeneration
    XCTAssertNotEqual(gen1, gen2)
    XCTAssertFalse(panel.shouldApplyHide(forGeneration: gen1))
    XCTAssertTrue(panel.shouldApplyHide(forGeneration: gen2))

    panel.hideImmediately()
    XCTAssertFalse(panel.shouldApplyHide(forGeneration: gen2))
  }

  // MARK: - B5: EventSimulator overlay probe skip & NoticeHUDWindow sizing

  func testShouldProbeOverlaySearchSkipsNonOverlayBundles() {
    XCTAssertFalse(
      EventSimulator.shouldProbeOverlaySearch(
        strategy: .hybrid(backspaceDelayMicroseconds: 800),
        focusedBundleForCurrentKey: "com.apple.Notes"))
    XCTAssertTrue(
      EventSimulator.shouldProbeOverlaySearch(
        strategy: .hybrid(backspaceDelayMicroseconds: 800),
        focusedBundleForCurrentKey: "com.apple.Spotlight"))
    XCTAssertTrue(
      EventSimulator.shouldProbeOverlaySearch(
        strategy: .hybrid(backspaceDelayMicroseconds: 800),
        focusedBundleForCurrentKey: nil))
    XCTAssertFalse(
      EventSimulator.shouldProbeOverlaySearch(
        strategy: .axDirect,
        focusedBundleForCurrentKey: nil))
  }

  func testNoticeHUDWindowContentSizeWithinBounds() {
    let short = NoticeHUDWindow.contentSize(title: "Cảnh báo", message: "Ngắn gọn.")
    let long = NoticeHUDWindow.contentSize(
      title: "vkey không nhận được phím",
      message: "Ứng dụng đang giữ Secure Input dù bạn không ở ô mật khẩu, vui lòng kiểm tra lại.")
    XCTAssertGreaterThanOrEqual(short.width, 260)
    XCTAssertLessThanOrEqual(long.width, 380)
    XCTAssertGreaterThan(long.height, short.height)
  }
}
