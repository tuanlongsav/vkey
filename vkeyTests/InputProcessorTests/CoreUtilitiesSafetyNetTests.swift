//
//  CoreUtilitiesSafetyNetTests.swift
//  vkeyTests
//
//  Lưới test trực tiếp cho các tiện ích lõi và hạ tầng chưa có unit test riêng
//  (`VietnameseSyllableKey`, `LazyBox`, `TypoUndoTracker`, `LeftContext`,
//  `AutoCapitalizer`, `ModifierFormatting`, `FileExportService.readTextFile`,
//  `LockedSnapshot`, `Dictionary.trimTop`).
//

import AppKit
import Foundation
import XCTest
@testable import VKeyCore
@testable import vkey

final class CoreUtilitiesSafetyNetTests: XCTestCase {

  // MARK: - VietnameseText & VietnameseSyllableKey

  func testStringASCIIFastPathsMatchGeneralPaths() {
    XCTAssertEqual("".normalizedDictionaryToken, "")
    XCTAssertEqual("hello".normalizedDictionaryToken, "hello")
    XCTAssertEqual("HeLLo".normalizedDictionaryToken, "hello")
    XCTAssertEqual("  HeLLo \n".normalizedDictionaryToken, "hello")
    XCTAssertEqual("  Tiếng  ".normalizedDictionaryToken, "tiếng")

    XCTAssertEqual("".nfcLowercased, "")
    XCTAssertEqual("abc".nfcLowercased, "abc")
    XCTAssertEqual("AbC".nfcLowercased, "abc")
    XCTAssertEqual(" AbC ".nfcLowercased, " abc ")
    let nfd = "Tiếng".decomposedStringWithCanonicalMapping
    XCTAssertEqual(nfd.nfcLowercased, "tiếng")
    XCTAssertEqual(nfd.nfcDictionaryToken, "tiếng")
  }

  func testVietnameseSyllableKeyCanonicalNFDAndSpaceSeparation() {
    // Kiểu cũ vs kiểu mới & hoa/thường cho cùng khoá
    XCTAssertEqual(VietnameseSyllableKey.canonicalKey("khoẻ"), "khoe3")
    XCTAssertEqual(VietnameseSyllableKey.canonicalKey("khỏe"), "khoe3")
    XCTAssertEqual(VietnameseSyllableKey.canonicalKey("KHOẺ"), "khoe3")
    XCTAssertEqual(VietnameseSyllableKey.canonicalKey("người"), "ngUPi2")
    XCTAssertEqual(VietnameseSyllableKey.canonicalKey("đa"), "Da0")

    // NFD chuẩn đặt U+0323 (nặng) trước U+0302/U+0306 (`ậ`, `ặ`, `ệ`, `ộ`)
    for word in ["chậm", "mặt", "việt", "một"] {
      let nfd = word.decomposedStringWithCanonicalMapping
      XCTAssertEqual(
        VietnameseSyllableKey.canonicalKey(nfd),
        VietnameseSyllableKey.canonicalKey(word),
        "NFD và NFC phải cho cùng khoá với \(word)"
      )
    }

    // U+0340 / U+0341 (combining grave/acute tone mark)
    XCTAssertEqual(VietnameseSyllableKey.canonicalKey("a\u{0341}"), "a1")
    XCTAssertEqual(VietnameseSyllableKey.canonicalKey("a\u{0340}"), "a2")

    // Hai dấu thanh → nil
    XCTAssertNil(VietnameseSyllableKey.canonicalKey("á\u{0300}"))

    // Tách không gian khoá `"\0"` giữa chữ số VNI (`tin1`) và khoá canonical (`tín` → `tin1`)
    XCTAssertEqual(VietnameseSyllableKey.lookupKey("tín"), "tin1")
    XCTAssertEqual(VietnameseSyllableKey.lookupKey("tin1"), "\u{0}tin1")
    XCTAssertNotEqual(VietnameseSyllableKey.lookupKey("tín"), VietnameseSyllableKey.lookupKey("tin1"))

    // phraseLookupKey
    XCTAssertEqual(
      VietnameseSyllableKey.phraseLookupKey(["Sức", "khỏe"]),
      VietnameseSyllableKey.phraseLookupKey(from: "sức khoẻ")
    )
    XCTAssertEqual(VietnameseSyllableKey.foldedASCII("Đặng"), "dang")
  }

  // MARK: - LazyBox

  func testLazyBoxEvaluatesOnce() {
    var calls = 0
    let box = LazyBox { () -> Int in
      calls += 1
      return 42
    }
    XCTAssertEqual(calls, 0)
    XCTAssertEqual(box.value(), 42)
    XCTAssertEqual(box.value(), 42)
    XCTAssertEqual(calls, 1)
  }

  // MARK: - TypoUndoTracker

  func testTypoUndoTrackerLifecycle() {
    var tracker = TypoUndoTracker()
    let undo = TypoUndoTracker.Undo(
      shownBefore: "khoongg", rawKeys: "khoongg", corrected: "không", shownAfter: "không "
    )

    tracker.arm(undo)
    XCTAssertEqual(tracker.pending, undo)
    XCTAssertEqual(tracker.take(), undo)
    XCTAssertNil(tracker.pending)
    XCTAssertNil(tracker.take())

    tracker.arm(undo)
    tracker.cancel()
    XCTAssertNil(tracker.pending)

    // PendingRejection: chỉ trả undo khi endsWord == true và keys trùng restoredKeys
    tracker.holdRejection(undo, restoredKeys: "khoongg")
    XCTAssertNil(tracker.resolveRejection(endsWord: false, keys: "khoongg"))
    XCTAssertNil(tracker.pendingRejection)

    tracker.holdRejection(undo, restoredKeys: "khoongg")
    XCTAssertNil(tracker.resolveRejection(endsWord: true, keys: "khoong"))
    XCTAssertNil(tracker.pendingRejection)

    tracker.holdRejection(undo, restoredKeys: "khoongg")
    XCTAssertEqual(tracker.resolveRejection(endsWord: true, keys: "khoongg"), undo)
    XCTAssertNil(tracker.pendingRejection)

    tracker.holdRejection(undo, restoredKeys: "khoongg")
    tracker.dropRejection()
    XCTAssertNil(tracker.pendingRejection)
  }

  // MARK: - LeftContext

  func testLeftContextPushReplaceAndCap() {
    var ctx = LeftContext()
    let valid: Set<String> = ["một", "hai", "ba", "bốn", "chỉ", "nhà"]

    for w in ["Một", "hai", "ba", "bốn"] {
      ctx.push(w) { valid.contains($0) }
    }
    XCTAssertEqual(ctx.words, ["hai", "ba", "bốn"])
    XCTAssertNil(ctx.previous)

    // Từ hỏng cắt words nhưng giữ previous kèm contextBefore
    let broken = LeftContext.PreviousWord(
      rawKeys: "chhi", shown: "chhi", firstLetterAutoCapitalized: false, appBundleId: "app"
    )
    ctx.push("chhi", brokenWord: broken) { valid.contains($0) }
    XCTAssertTrue(ctx.words.isEmpty)
    XCTAssertEqual(ctx.previous?.contextBefore, ["hai", "ba", "bốn"])

    // replacePrevious giữ tối đa maxWords = 3
    ctx.replacePrevious(with: "chỉ")
    XCTAssertEqual(ctx.words, ["ba", "bốn", "chỉ"])
    XCTAssertNil(ctx.previous)

    // autoCorrected == true vừa vào words vừa giữ previous
    let auto = LeftContext.PreviousWord(
      rawKeys: "nhaf", shown: "nhà", firstLetterAutoCapitalized: false,
      appBundleId: "app", autoCorrected: true
    )
    ctx.push("nhà", brokenWord: auto) { valid.contains($0) }
    XCTAssertEqual(ctx.words, ["bốn", "chỉ", "nhà"])
    XCTAssertEqual(ctx.previous?.contextBefore, ["ba", "bốn", "chỉ"])
    XCTAssertEqual(ctx.previous?.autoCorrected, true)

    ctx.removeAll()
    XCTAssertTrue(ctx.words.isEmpty)
    XCTAssertNil(ctx.previous)
  }

  // MARK: - AutoCapitalizer

  func testAutoCapitalizerStateTransitions() {
    var cap = AutoCapitalizer()

    // `.` rồi Space → viết hoa chữ cái thường đầu tiên
    cap.handlePunctuation(".")
    XCTAssertTrue(cap.sentenceJustEnded)
    XCTAssertFalse(cap.pendingCapitalize)

    cap.handleTaskKey(.Space)
    XCTAssertTrue(cap.pendingCapitalize)

    // Space thừa giữ nguyên pendingCapitalize
    cap.handleTaskKey(.Space)
    XCTAssertTrue(cap.pendingCapitalize)

    let first = cap.transformIncomingChar("a", enabled: true)
    XCTAssertEqual(first.char, "A")
    XCTAssertTrue(first.didAutoCapitalize)
    XCTAssertFalse(cap.pendingCapitalize)

    // Dấu phẩy không bật đầu câu
    cap.handlePunctuation(",")
    cap.handleTaskKey(.Space)
    XCTAssertFalse(cap.pendingCapitalize)

    // Enter bật đầu câu; chữ số hoặc reset huỷ chờ
    cap.handleTaskKey(.Enter)
    XCTAssertTrue(cap.pendingCapitalize)
    let digit = cap.transformIncomingChar("1", enabled: true)
    XCTAssertEqual(digit.char, "1")
    XCTAssertFalse(digit.didAutoCapitalize)
    XCTAssertFalse(cap.pendingCapitalize)

    cap.handleTaskKey(.Enter)
    cap.reset()
    XCTAssertFalse(cap.pendingCapitalize)
    XCTAssertFalse(cap.sentenceJustEnded)
  }

  // MARK: - Platform & App Helpers

  func testFormatModifierMaskCanonicalOrder() {
    XCTAssertEqual(formatModifierMask(0), "")
    let all: NSEvent.ModifierFlags = [.command, .shift, .option, .control]
    XCTAssertEqual(formatModifierMask(Int(all.rawValue)), "⌃⌥⇧⌘")
    let shiftOpt: NSEvent.ModifierFlags = [.shift, .option]
    XCTAssertEqual(formatModifierMask(Int(shiftOpt.rawValue)), "⌥⇧")
  }

  func testFileExportServiceReadTextFileUTF8AndFallback() throws {
    let dir = FileManager.default.temporaryDirectory
      .appendingPathComponent("vkey-readtext-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let utf8URL = dir.appendingPathComponent("utf8.txt")
    try "Việt Nam\n".write(to: utf8URL, atomically: true, encoding: .utf8)
    XCTAssertEqual(FileExportService.readTextFile(at: utf8URL), "Việt Nam\n")

    let utf16URL = dir.appendingPathComponent("utf16.txt")
    try "Xin chào".write(to: utf16URL, atomically: true, encoding: .utf16)
    XCTAssertEqual(FileExportService.readTextFile(at: utf16URL), "Xin chào")
  }

  // MARK: - LockedSnapshot & Dictionary.trimTop

  func testLockedSnapshotReadReplaceAndMutate() {
    let box = LockedSnapshot<Int>(1)
    XCTAssertEqual(box.value, 1)
    box.replace(with: 5)
    XCTAssertEqual(box.value, 5)
    box.mutate { $0 += 3 }
    XCTAssertEqual(box.value, 8)
  }

  func testDictionaryTrimTopRespectsHysteresisAndForce() {
    // maxCount = 4 → ngưỡng mặc định = 4 + 1 = 5 (chỉ cắt khi count > 5)
    var d: [String: Int] = ["a": 1, "b": 2, "c": 3, "d": 4, "e": 5]
    d.trimTop(to: 4) { $0.value > $1.value }
    XCTAssertEqual(d.count, 5, "Chưa vượt biên +25% thì giữ nguyên")

    d["f"] = 6
    d.trimTop(to: 4) { $0.value > $1.value }
    XCTAssertEqual(Set(d.keys), Set(["c", "d", "e", "f"]))

    // force: true cắt ngay khi count > maxCount
    d["g"] = 7
    d.trimTop(to: 4, force: true) { $0.value > $1.value }
    XCTAssertEqual(Set(d.keys), Set(["d", "e", "f", "g"]))
  }

  // MARK: - MacroIndex & withPhraseLookupUTF8 parity

  func testMacroIndexMatchesArrayLookup() {
    let macros = [
      Macro(from: "", to: "ignored"),
      Macro(from: "empty", to: ""),
      Macro(from: "vn", to: "việt nam"),
      Macro(from: "vn", to: "duplicate-ignored"),
      Macro(from: "VN", to: "VIỆT NAM HOA"),
      Macro(from: "omw", to: "on my way"),
    ]
    let index = MacroExpander.MacroIndex(macros: macros)
    let cases: [(current: String, raw: String)] = [
      ("vn", "vn"), ("Vn", "Vn"), ("VN", "VN"),
      ("ơm", "omw"), ("Ơm", "omw"), ("khac", "khac"), ("", ""),
    ]
    for c in cases {
      XCTAssertEqual(
        index.macroTarget(for: c.current, rawKeys: c.raw, endingChar: " "),
        MacroExpander.macroTarget(for: c.current, rawKeys: c.raw, endingChar: " ", macros: macros),
        "MacroIndex phải khớp 100% với bản mảng cho \(c)"
      )
    }
  }

  func testWithPhraseLookupUTF8MatchesPhraseLookupKey() {
    let samples: [[String]] = [
      [],
      ["sức", "khỏe"],
      ["Sức", "khoẻ".decomposedStringWithCanonicalMapping],
      ["công", "nghệ", "thông", "tin"],
      ["tin1", "tín"],
      [" ", "việt"],
      [String(repeating: "a", count: 80), String(repeating: "b", count: 80)],
    ]
    for words in samples {
      let expected = Array(VietnameseSyllableKey.phraseLookupKey(words).utf8)
      let actual = VietnameseSyllableKey.withPhraseLookupUTF8(words) { Array($0) }
      XCTAssertEqual(actual, expected, "withPhraseLookupUTF8 lệch cho \(words)")
    }
  }
}
