import CoreGraphics
import XCTest

@testable import vkey

/// T2: phím vkey để đi thẳng trong lúc `simulationQueue` còn lệnh thay chữ dở phải được
/// hoãn và phát lại SAU lệnh đó (đo trên máy thật: Tools/probe/README.md, mục T2).
final class KeyOrderingTests: XCTestCase {
  private var savedPoster: ((CGEvent) -> Void)?
  private var savedGrace: UInt64 = 0
  private var replayed: [CGEvent] = []
  private let lock = NSLock()

  override func setUp() {
    super.setUp()
    savedPoster = EventSimulator.replayPoster
    savedGrace = EventSimulator.drainGraceNanoseconds
    EventSimulator.drainGraceNanoseconds = 0
    EventSimulator.replayPoster = { [weak self] event in
      guard let self else { return }
      lock.lock()
      replayed.append(event)
      lock.unlock()
    }
    _ = EventSimulator.drainRecordedOutputForTests()
  }

  override func tearDown() {
    _ = EventSimulator.drainRecordedOutputForTests()
    if let savedPoster { EventSimulator.replayPoster = savedPoster }
    EventSimulator.drainGraceNanoseconds = savedGrace
    super.tearDown()
  }

  private func keyDown(_ code: CGKeyCode, text: String? = nil, flags: CGEventFlags = []) -> CGEvent {
    let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true)!
    event.flags = flags
    if let text {
      let units = Array(text.utf16)
      event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
    }
    return event
  }

  private func unicode(of event: CGEvent) -> String {
    var length = 0
    var units = [UniChar](repeating: 0, count: 8)
    event.keyboardGetUnicodeString(maxStringLength: 8, actualStringLength: &length, unicodeString: &units)
    return String(utf16CodeUnits: units, count: length)
  }

  /// Phím chữ phát lại đúng dạng vkey phát chữ (mã `unicodeOnly` + chuỗi): Chrome đảo thứ
  /// tự giữa dạng đó và phím có mã thật. Phím khác giữ mã phím và cờ.
  func testReplayedTextKeyUsesUnicodeOnlyFormAndOtherKeysKeepKeyCode() throws {
    let letter = try XCTUnwrap(EventSimulator.replayEvent(of: keyDown(2, text: "D", flags: .maskShift)))
    XCTAssertEqual(letter.getIntegerValueField(.keyboardEventKeycode), Int64(EventSimulator.KeyCode.unicodeOnly))
    XCTAssertEqual(unicode(of: letter), "D")
    XCTAssertEqual(letter.type, .keyDown)

    let paste = try XCTUnwrap(EventSimulator.replayEvent(of: keyDown(9, text: "v", flags: .maskCommand)))
    XCTAssertEqual(paste.getIntegerValueField(.keyboardEventKeycode), 9, "⌘V giữ mã phím")
    XCTAssertTrue(paste.flags.contains(.maskCommand))

    let enter = try XCTUnwrap(EventSimulator.replayEvent(of: keyDown(36, text: "\r")))
    XCTAssertEqual(enter.getIntegerValueField(.keyboardEventKeycode), 36, "Return giữ mã phím")

    XCTAssertTrue(EventSimulator.isPlainText(Array(" ".utf16), flags: []))
    XCTAssertTrue(EventSimulator.isPlainText(Array("ề".utf16), flags: .maskShift))
    XCTAssertFalse(EventSimulator.isPlainText(Array("\u{F702}".utf16), flags: []), "mũi tên")
    XCTAssertFalse(EventSimulator.isPlainText(Array("\u{7F}".utf16), flags: []), "⌫")
    XCTAssertFalse(EventSimulator.isPlainText(Array("a".utf16), flags: .maskAlternate))
    XCTAssertFalse(EventSimulator.isPlainText([], flags: []))
  }

  func testPassThroughGoesStraightWhenNothingPending() {
    XCTAssertFalse(EventSimulator.hasPendingSends)
    let event = keyDown(2)
    let result = EventSimulator.orderAfterPendingSends(Unmanaged.passUnretained(event))
    XCTAssertTrue(result?.takeUnretainedValue() === event, "không có việc dở: trả đúng event gốc")
    _ = EventSimulator.drainRecordedOutputForTests()
    XCTAssertTrue(replayed.isEmpty)
  }

  func testSwallowedEventStaysSwallowed() {
    let gate = DispatchSemaphore(value: 0)
    EventSimulator.simulationQueueAsync { gate.wait() }
    XCTAssertNil(EventSimulator.orderAfterPendingSends(nil), "vkey đã nuốt phím: không phát lại gì")
    gate.signal()
    _ = EventSimulator.drainRecordedOutputForTests()
    XCTAssertTrue(replayed.isEmpty)
  }

  func testPassThroughWaitsBehindPendingSendAndIsReplayedInOrder() {
    let gate = DispatchSemaphore(value: 0)
    var order: [String] = []
    let orderLock = NSLock()
    EventSimulator.simulationQueueAsync {
      gate.wait()
      orderLock.lock(); order.append("thay chữ"); orderLock.unlock()
    }
    XCTAssertTrue(EventSimulator.hasPendingSends)

    let saved = EventSimulator.replayPoster
    EventSimulator.replayPoster = { event in
      guard event.type == .keyDown else { return saved(event) }
      var length = 0
      var units = [UniChar](repeating: 0, count: 8)
      event.keyboardGetUnicodeString(maxStringLength: 8, actualStringLength: &length, unicodeString: &units)
      let text = String(utf16CodeUnits: units, count: length)
      orderLock.lock(); order.append("phím \(text)"); orderLock.unlock()
      saved(event)
    }
    defer { EventSimulator.replayPoster = saved }

    let d = keyDown(2, text: "d")
    let i = keyDown(34, text: "i")
    XCTAssertNil(EventSimulator.orderAfterPendingSends(Unmanaged.passUnretained(d)), "phải nuốt event gốc")
    XCTAssertNil(EventSimulator.orderAfterPendingSends(Unmanaged.passUnretained(i)), "phím sau cũng xếp hàng")

    gate.signal()
    _ = EventSimulator.drainRecordedOutputForTests()
    XCTAssertEqual(order, ["thay chữ", "phím d", "phím i"])
    XCTAssertFalse(EventSimulator.hasPendingSends)
    XCTAssertEqual(replayed.map(\.type), [.keyDown, .keyUp, .keyDown, .keyUp], "phím chữ đi đủ cặp down+up")
    for event in replayed {
      XCTAssertEqual(
        event.getIntegerValueField(.eventSourceUserData), EventSimulator.replayedKeyMarker,
        "bản phát lại mang dấu để EventHook cho đi thẳng")
    }
    XCTAssertFalse(replayed.contains { $0 === d || $0 === i }, "phát BẢN SAO, không phát lại event gốc")
  }
}
