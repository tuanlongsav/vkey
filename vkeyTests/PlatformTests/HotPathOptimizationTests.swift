import CoreGraphics
import Defaults
import XCTest

@testable import vkey

/// GĐ3: phần thuần của các tối ưu đường nóng — đệm phân loại ô theo phần tử, quyết
/// định có chụp AX mỗi phím không, và bộ đệm công tắc `HotPathFlags`.
final class HotPathOptimizationTests: XCTestCase {

  // MARK: - Đệm theo phần tử

  private typealias Cache = Focused.ElementTTLCache<String, Focused.FieldKind>

  func testCacheHitsOnlyForSameElementWithinTTL() {
    var cache = Cache(ttlNanoseconds: 1_000)
    cache.store("omnibox", .windowField, now: 100)
    XCTAssertEqual(cache.lookup("omnibox", now: 500, same: ==), .windowField)
    XCTAssertNil(cache.lookup("web-input", now: 500, same: ==), "khác phần tử: leo lại")
    XCTAssertNil(cache.lookup("omnibox", now: 1_100, same: ==), "hết hạn: leo lại")
  }

  func testCacheClearAndOverwrite() {
    var cache = Cache(ttlNanoseconds: 1_000)
    cache.store("a", .webContent, now: 0)
    cache.clear()
    XCTAssertNil(cache.lookup("a", now: 1, same: ==), "refreshAsync xoá đệm")
    cache.store("a", .webContent, now: 0)
    cache.store("b", .nativePanel, now: 10)
    XCTAssertNil(cache.lookup("a", now: 11, same: ==), "chỉ giữ phần tử gần nhất")
    XCTAssertEqual(cache.lookup("b", now: 11, same: ==), .nativePanel)
  }

  func testInvalidateFieldKindCacheIsCallableFromAnyThread() {
    let done = expectation(description: "nền")
    DispatchQueue.global().async {
      Focused.invalidateFieldKindCache()
      done.fulfill()
    }
    Focused.invalidateFieldKindCache()
    wait(for: [done], timeout: 2)
  }

  // MARK: - Có chụp AX mỗi phím không

  func testSnapshotNeededWhileTypingOrSmartSwitch() {
    XCTAssertTrue(EventHook.needsKeystrokeSnapshot(processing: true, smartSwitchEnabled: false, flags: []))
    XCTAssertTrue(EventHook.needsKeystrokeSnapshot(processing: false, smartSwitchEnabled: true, flags: []))
    XCTAssertTrue(
      EventHook.needsKeystrokeSnapshot(processing: true, smartSwitchEnabled: true, flags: .maskShift),
      "Shift vẫn là gõ chữ")
  }

  func testSnapshotSkippedWhenVkeyCannotEmit() {
    XCTAssertFalse(
      EventHook.needsKeystrokeSnapshot(processing: false, smartSwitchEnabled: false, flags: []),
      "tắt gõ, tắt Smart Switch: không ai đọc kết quả")
    for mod: CGEventFlags in [.maskCommand, .maskControl, .maskAlternate, [.maskCommand, .maskShift]] {
      XCTAssertFalse(
        EventHook.needsKeystrokeSnapshot(processing: true, smartSwitchEnabled: true, flags: mod),
        "phím tắt \(mod.rawValue): InputProcessor không phát chữ")
    }
  }

  // MARK: - HotPathFlags

  func testHotPathFlagsFollowDefaultsImmediately() {
    let saved = (Defaults[.spellCheckEnabled], Defaults[.keepWordModifier], Defaults[.smartSwitchEnabled])
    defer {
      Defaults[.spellCheckEnabled] = saved.0
      Defaults[.keepWordModifier] = saved.1
      Defaults[.smartSwitchEnabled] = saved.2
    }
    Defaults[.spellCheckEnabled] = true
    XCTAssertTrue(HotPathFlags.current.spellCheckEnabled)
    Defaults[.spellCheckEnabled] = false
    XCTAssertFalse(HotPathFlags.current.spellCheckEnabled, "đổi khoá thấy ngay (KVO đồng bộ)")
    Defaults[.keepWordModifier] = KeepWordModifier.option
    XCTAssertEqual(HotPathFlags.current.keepWordModifier, KeepWordModifier.option)
    Defaults[.smartSwitchEnabled] = !saved.2
    XCTAssertEqual(HotPathFlags.current.smartSwitchEnabled, !saved.2)
  }
}
