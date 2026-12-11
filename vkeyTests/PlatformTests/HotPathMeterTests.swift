import CoreGraphics
import XCTest

@testable import vkey

/// GĐ3: bộ gom số của bộ đo đường nóng (phần thuần, không cần event tap).
final class HotPathMeterTests: XCTestCase {

  func testKindMapping() {
    XCTAssertEqual(HotPathRecorder.Kind.of(.keyDown, processing: true), .keyDownOn)
    XCTAssertEqual(HotPathRecorder.Kind.of(.keyDown, processing: false), .keyDownOff)
    XCTAssertEqual(HotPathRecorder.Kind.of(.flagsChanged, processing: true), .flagsChanged)
    XCTAssertEqual(HotPathRecorder.Kind.of(.rightMouseDown, processing: false), .mouseDown)
    XCTAssertEqual(HotPathRecorder.Kind.of(.tapDisabledByTimeout, processing: true), .other)
  }

  func testPercentileNearestRank() {
    let sorted: [UInt32] = Array(1...100)
    XCTAssertEqual(HotPathRecorder.percentile(sorted, 50), 50)
    XCTAssertEqual(HotPathRecorder.percentile(sorted, 95), 95)
    XCTAssertEqual(HotPathRecorder.percentile(sorted, 99), 99)
    XCTAssertEqual(HotPathRecorder.percentile(sorted, 100), 100)
    XCTAssertEqual(HotPathRecorder.percentile([UInt32](), 50), 0)
    XCTAssertEqual(HotPathRecorder.percentile([UInt32(7)], 99), 7)
  }

  func testRecordRespectsCapacityButKeepsCount() {
    let r = HotPathRecorder(capacity: 3)
    for i in 0..<5 {
      r.record(kind: .keyDownOn, totalNs: UInt64(i * 1000), focusNs: 0, axMessages: i)
    }
    XCTAssertEqual(r.counts[HotPathRecorder.Kind.keyDownOn.rawValue], 5)
    XCTAssertEqual(r.totalNs[HotPathRecorder.Kind.keyDownOn.rawValue].count, 3)
  }

  func testValuesClampInsteadOfTrapping() {
    let r = HotPathRecorder()
    r.record(kind: .mouseDown, totalNs: UInt64.max, focusNs: UInt64.max, axMessages: 1_000_000)
    let i = HotPathRecorder.Kind.mouseDown.rawValue
    XCTAssertEqual(r.totalNs[i], [UInt32.max])
    XCTAssertEqual(r.axMessages[i], [UInt16.max])
  }

  func testSummaryAndReset() {
    let r = HotPathRecorder()
    r.record(kind: .keyDownOn, totalNs: 120_000, focusNs: 80_000, axMessages: 12)
    r.record(kind: .keyDownOn, totalNs: 40_000, focusNs: 30_000, axMessages: 6)
    r.noteTapDisabled()
    r.noteFieldKind("windowField")
    r.noteMidWord(kindChanged: true, axisFlipped: false)
    let text = r.summary(header: "đầu")
    XCTAssertTrue(text.hasPrefix("đầu\n"))
    XCTAssertTrue(text.contains("keyDown (bật gõ)"))
    XCTAssertFalse(text.contains("keyDown (tắt gõ)"), "loại không có mẫu thì không in")
    XCTAssertTrue(text.contains("120.0"), "max 120 µs")
    XCTAssertTrue(text.contains("tap bị macOS tắt: 1"))
    XCTAssertTrue(text.contains("windowField 1"))
    XCTAssertTrue(text.contains("phân loại ô đổi 1, trục NFC/NFD lật 0"))

    r.reset()
    XCTAssertEqual(r.counts.reduce(0, +), 0)
    XCTAssertEqual(r.tapDisabled, 0)
    XCTAssertTrue(r.fieldKindCounts.isEmpty)
    XCTAssertEqual(r.midWordKindChanges, 0)
  }

  func testMeterOffByDefaultPassesThrough() throws {
    // Bộ đo tắt (khoá ẩn chưa đặt cho app chủ của test): `measure` chỉ gọi thân hàm.
    try XCTSkipIf(HotPathMeter.isEnabled, "khoá debug-hot-path-meter đang bật trên máy này")
    var called = false
    let out = HotPathMeter.measure(type: .keyDown, processing: true) {
      called = true
      return nil
    }
    XCTAssertTrue(called)
    XCTAssertNil(out)
    XCTAssertEqual(HotPathMeter.timeFocus { 42 }, 42)
  }
}
