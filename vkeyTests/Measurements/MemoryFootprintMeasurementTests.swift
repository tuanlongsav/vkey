import Darwin
import XCTest

@testable import VKeyCore
import VKeyPhraseTable
@testable import vkey

/// Bộ ĐO (không phải bộ kiểm): bộ nhớ heap mỗi bảng từ điển giữ suốt phiên. Chỉ chạy khi
/// `TEST_RUNNER_VKEY_MEASURE=1`; in ra stdout và ghi `/tmp/vkey-memory-measure.txt`.
///
///     TEST_RUNNER_VKEY_MEASURE=1 xcodebuild -project vkey.xcodeproj -scheme vkey \
///       -destination 'platform=macOS' -derivedDataPath /tmp/vkey-dd-gd6 \
///       -only-testing:vkeyTests/MemoryFootprintMeasurementTests test
///
/// Mỗi bảng dựng lại từ đầu (đọc tệp, không dùng bản `static let` đã nạp — chuỗi > 15 byte
/// của Swift dùng chung bộ nhớ khi sao chép nên sao chép một `Set` sẵn có đo ra ~0), giữ sống
/// trong lúc đo, rồi thả. Số là `malloc_zone_statistics(nil).size_in_use` sau − trước
/// (byte heap đang dùng, gồm cả phần dư của khối malloc), trung vị của 3 lần. Gói cập nhật
/// (`lexicon-update.json`) và dữ liệu thống kê của máy được chép vào thư mục tạm rồi đọc
/// từ đó; không có thì bỏ dòng tương ứng.
final class MemoryFootprintMeasurementTests: XCTestCase {
  private static let outputPath = "/tmp/vkey-memory-measure.txt"
  private static let repeats = 3

  override func setUpWithError() throws {
    try super.setUpWithError()
    guard ProcessInfo.processInfo.environment["VKEY_MEASURE"] == "1" else {
      throw XCTSkip("Bộ đo chỉ chạy khi TEST_RUNNER_VKEY_MEASURE=1")
    }
  }

  // MARK: - Đo

  private static func heapInUse() -> Int {
    var stats = malloc_statistics_t()
    malloc_zone_statistics(nil, &stats)
    return Int(stats.size_in_use)
  }

  private static func physFootprint() -> Int {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(
      MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    let kr = withUnsafeMutablePointer(to: &info) {
      $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
        task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
      }
    }
    return kr == KERN_SUCCESS ? Int(info.phys_footprint) : 0
  }

  private struct Row {
    let name: String
    let entries: Int
    let heapBytes: Int
    let note: String
  }

  private var rows: [Row] = []

  /// Dựng `build` `repeats` lần, mỗi lần đo heap trước / sau khi dựng (giữ kết quả sống
  /// tới sau lần đo), lấy trung vị.
  private func measure(_ name: String, note: String = "", _ build: () -> (AnyObject, Int)) {
    var deltas: [Int] = []
    var entries = 0
    for _ in 0..<Self.repeats {
      let before = Self.heapInUse()
      let (holder, n) = build()
      let after = Self.heapInUse()
      withExtendedLifetime(holder) {}
      deltas.append(after - before)
      entries = n
    }
    deltas.sort()
    rows.append(Row(name: name, entries: entries, heapBytes: deltas[deltas.count / 2], note: note))
  }

  private final class Box<T> {
    let value: T
    init(_ value: T) { self.value = value }
  }

  // MARK: - Dữ liệu

  private static func resourceText(_ name: String, _ ext: String) -> String {
    Bundle.textResource(name, withExtension: ext) ?? ""
  }

  /// Tách theo LF như `EmbeddedLexiconData` (chuẩn hoá `normalizedDictionaryToken`).
  private static func tokenSet(_ raw: String) -> Set<String> {
    var words = Set<String>()
    for line in raw.utf8.split(separator: 0x0A) {
      let token = String(Substring(line)).normalizedDictionaryToken
      if !token.isEmpty { words.insert(token) }
    }
    return words
  }

  private static func normalizedSet(_ list: [String]) -> Set<String> {
    var s = Set<String>()
    s.reserveCapacity(list.count)
    for w in list {
      let t = w.normalizedDictionaryToken
      if !t.isEmpty { s.insert(t) }
    }
    return s
  }

  private static let supportDir = FileManager.default
    .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("vkey", isDirectory: true)

  /// Chép (chỉ đọc nguồn) dữ liệu của máy vào thư mục tạm.
  private static func scratchCopy(_ relative: String) -> URL? {
    let src = supportDir.appendingPathComponent(relative)
    guard FileManager.default.fileExists(atPath: src.path) else { return nil }
    let dir = URL(fileURLWithPath: NSTemporaryDirectory())
      .appendingPathComponent("vkey-memory-measure-\(ProcessInfo.processInfo.processIdentifier)")
    let dst = dir.appendingPathComponent(relative)
    try? FileManager.default.createDirectory(
      at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? FileManager.default.removeItem(at: dst)
    guard (try? FileManager.default.copyItem(at: src, to: dst)) != nil else { return nil }
    return dst
  }

  // MARK: - Test

  func testMeasureDictionaryMemory() throws {
    let footprintStart = Self.physFootprint()
    let sylTSV = Self.resourceText("autocorrect-syllables", "tsv")
    let phraseText = Self.resourceText("autocorrect-phrases", "txt")
    let syllablesTxt = Self.resourceText("syllables", "txt")
    let englishTxt = Self.resourceText("english-common", "txt")

    // AutocorrectDictionary: tách phần bằng cách nạp từng phần dữ liệu.
    measure("AutocorrectDictionary: chỉ âm tiết (frequency)") {
      let d = AutocorrectDictionary(syllableTSV: sylTSV, phraseText: "")
      d.warmUp()
      return (d, 0)
    }
    measure("AutocorrectDictionary: âm tiết + cụm (frequency + bảng cụm, gồm tiền tố)") {
      let d = AutocorrectDictionary(syllableTSV: sylTSV, phraseText: phraseText)
      d.warmUp()
      return (d, phraseText.utf8.split(separator: 0x0A).count)
    }
    measure(
      "AutocorrectDictionary: âm tiết + cụm ánh xạ autocorrect-phrases.bin (đường mặc định)",
      note: "mmap chỉ đọc: trang sạch của tệp không tính vào heap lẫn footprint"
    ) {
      let d = AutocorrectDictionary(
        syllableTSV: sylTSV, phraseText: "",
        prebuiltPhrases: AutocorrectDictionary.bundledPhraseTable())
      d.warmUp()
      return (d, d.usesPrebuiltPhraseTable ? 1 : 0)
    }
    measure(
      "AutocorrectDictionary: đủ (+ BigramTable)",
      note: "BigramTable chép tệp .bin ra mảng Swift + chỉ mục từ vựng [String: Int]"
    ) {
      let d = AutocorrectDictionary(
        syllableTSV: sylTSV, phraseText: phraseText,
        bigramData: Bundle.dataResource("autocorrect-bigrams", withExtension: "bin"))
      d.warmUp()
      return (d, d.bigramTable.isEmpty ? 0 : 1)
    }
    // Hai cấu trúc cũ (trước GĐ6) của bảng cụm, dựng riêng cùng cách chuẩn hoá khoá — để so.
    var phraseKeys: [String] = []
    var prefixKeys = Set<String>()
    for line in phraseText.split(whereSeparator: \.isNewline) {
      let phrase = line.split(separator: "\t", maxSplits: 1).first ?? ""
      let words = phrase.split(separator: " ").map(String.init)
      guard AutocorrectDictionary.phraseSyllableRange.contains(words.count) else { continue }
      phraseKeys.append(VietnameseSyllableKey.phraseLookupKey(words))
      for n in 1..<words.count {
        prefixKeys.insert(VietnameseSyllableKey.phraseLookupKey(Array(words[0..<n])))
      }
    }
    let phraseKeyBytes = phraseKeys.reduce(0) { $0 + $1.utf8.count }
    let phraseKeysHeap = phraseKeys.filter { $0.utf8.count > 15 }.count
    let prefixHeap = prefixKeys.filter { $0.utf8.count > 15 }.count
    measure(
      "  (cũ) phrases [String: Int]",
      note: "\(phraseKeyBytes / 1024) KB UTF-8 khoá, \(phraseKeysHeap) khoá > 15 byte"
    ) {
      var d: [String: Int] = [:]
      for (i, k) in phraseKeys.enumerated() { d[String(decoding: Array(k.utf8), as: UTF8.self)] = i }
      return (Box(d), d.count)
    }
    measure("  (cũ) prefixes Set<String>", note: "\(prefixHeap) khoá > 15 byte") {
      var s = Set<String>()
      for k in prefixKeys { s.insert(String(decoding: Array(k.utf8), as: UTF8.self)) }
      return (Box(s), s.count)
    }

    // Bộ từ nhúng.
    measure("Âm tiết nhúng syllables.txt (Set)") {
      let s = Self.tokenSet(syllablesTxt)
      return (Box(s), s.count)
    }
    measure("Tiếng Anh nhúng english-common.txt (Set)", note: "chỉ nạp khi không có gói") {
      let s = Self.tokenSet(englishTxt)
      return (Box(s), s.count)
    }
    measure("SyllableIndex (âm tiết nhúng)") {
      let idx = SyllableIndex(words: Self.tokenSet(syllablesTxt))
      return (Box(idx), 0)
    }

    // Gói cập nhật của máy.
    var packageURL: URL?
    if let url = Self.scratchCopy("lexicon/lexicon-update.json"),
       let data = try? Data(contentsOf: url),
       let package = try? JSONDecoder().decode(LexiconUpdatePackage.self, from: data) {
      packageURL = url
      measure("Gói: giải mã lexicon-update.json (tạm, thả sau reload)", note: "đỉnh tạm, không giữ") {
        let p = try? JSONDecoder().decode(LexiconUpdatePackage.self, from: data)
        return (Box(p), data.count)
      }
      measure("Gói: vnLexicon (Set)") {
        let s = Self.normalizedSet(package.vietnamese)
        return (Box(s), s.count)
      }
      measure("Gói: enLexicon (Set, + englishWords)") {
        var s = Self.normalizedSet(package.english)
        s.formUnion(EmbeddedLexiconData.englishWords)
        return (Box(s), s.count)
      }
      measure("Gói: vnCanonicalKeys (Set)") {
        let vn = Self.normalizedSet(package.vietnamese)
        let s = Set(vn.compactMap { VietnameseSyllableKey.canonicalKey($0) })
        return (Box((vn, s)), s.count)
      }
      measure("Gói: SyllableIndex (vn + keep)") {
        let vn = Self.normalizedSet(package.vietnamese)
        let keep = Self.normalizedSet(package.keep).union(EmbeddedLexiconData.keepVietnameseWords)
        let idx = SyllableIndex(words: vn, extra: keep)
        return (Box((vn, idx)), vn.count)
      }
      measure("Gói: EnVnReference (en_vn_mapping)") {
        let ref = EnVnReference()
        ref.load(en2vn: package.enVnMapping, vn2en: package.vnEnMapping)
        return (ref, package.enVnMapping?.count ?? 0)
      }
    }

    // Toàn bộ LexiconManager (snapshot), và SuggestionService dựng trên nó.
    measure("LexiconManager (snapshot đủ\(packageURL == nil ? ", nhúng" : ", gói")) ") {
      let m = LexiconManager(
        updatePackageURL: packageURL
          ?? URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("no-package.json"))
      return (m, 0)
    }
    let manager = LexiconManager(
      updatePackageURL: packageURL
        ?? URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("no-package.json"))
    measure("SuggestionService (bảng gập dấu)") {
      let s = SuggestionService(lexiconManager: manager)
      s.warmUp()
      return (s, 0)
    }

    // Thống kê của máy.
    if let current = Self.scratchCopy("stats/current.json") {
      _ = Self.scratchCopy("stats/models/meaningful-usage.json")
      let store = StatsStore(storageDir: current.deletingLastPathComponent())
      measure("Thống kê: tuần hiện tại (current.json)") {
        let b = store.loadCurrentWeek()
        return (Box(b), 0)
      }
      if let model = store.loadModel(MeaningfulUsageModel.self, name: "meaningful-usage") {
        measure("Thống kê: MeaningfulUsageModel") {
          let m = store.loadModel(MeaningfulUsageModel.self, name: "meaningful-usage")
          return (Box(m), (m?.words.count ?? 0) + (m?.phrases.count ?? 0))
        }
        measure("PersonalUsage (từ MeaningfulUsageModel)") {
          let u = model.personalUsage()
          return (Box(u), u.words.count + u.phrases.count)
        }
      }
    }

    // Báo cáo.
    var lines: [String] = []
    lines.append("# vkey — bộ nhớ heap theo bảng (\(Date()))")
    lines.append("footprint tiến trình test lúc bắt đầu: \(footprintStart / 1024 / 1024) MB, lúc kết thúc: \(Self.physFootprint() / 1024 / 1024) MB")
    func pad(_ s: String, _ width: Int) -> String {
      s.count >= width ? s : s + String(repeating: " ", count: width - s.count)
    }
    func lpad(_ s: String, _ width: Int) -> String {
      s.count >= width ? s : String(repeating: " ", count: width - s.count) + s
    }
    lines.append(pad("bảng", 72) + lpad("mục", 10) + lpad("heap KB", 10) + "  ghi chú")
    for r in rows {
      lines.append(pad(r.name, 72) + lpad("\(r.entries)", 10) + lpad("\(r.heapBytes / 1024)", 10) + "  " + r.note)
    }
    let report = lines.joined(separator: "\n") + "\n"
    print(report)
    try report.write(toFile: Self.outputPath, atomically: true, encoding: .utf8)
  }

  // MARK: - So tốc độ bảng cụm cũ / mới trong cùng tiến trình

  /// A/B xen kẽ trong CÙNG tiến trình (miễn nhiễm máy bận hơn so `LatencyBenchmarkTests` giữa hai
  /// bản): dựng `[String: Int]` + `Set<String>` theo đúng đoạn mã nạp cũ (trước GĐ6) và
  /// `CompactPhraseTable.Builder` trên cùng các khoá đã chuẩn hoá; rồi tra cùng một bộ khoá
  /// (trúng + trượt). Ghi thêm vào `/tmp/vkey-memory-measure.txt`.
  func testPhraseTableSpeedAB() throws {
    let text = Bundle.textResource("autocorrect-phrases", withExtension: "txt") ?? ""
    var lines: [(words: [String], value: Int)] = []
    for line in text.split(separator: "\n") {
      let parts = line.split(separator: "\t", maxSplits: 1)
      let words = parts[0].split(separator: " ").map { VietnameseSyllableKey.lookupKey($0) }.filter { !$0.isEmpty }
      guard AutocorrectDictionary.phraseSyllableRange.contains(words.count) else { continue }
      lines.append((words, parts.count == 2 ? Int(parts[1]) ?? 100 : 100))
    }
    let utf8Count = text.utf8.count

    func buildOld() -> ([String: Int], Set<String>) {
      var phrases: [String: Int] = [:]
      var prefixes: Set<String> = []
      phrases.reserveCapacity(min(100_000, max(16, utf8Count / 16)))
      prefixes.reserveCapacity(min(70_000, max(16, utf8Count / 28)))
      for (words, value) in lines {
        let first = words[0]
        prefixes.insert(first)
        var phraseKey = first
        for idx in 1..<words.count {
          phraseKey.append(" ")
          phraseKey.append(words[idx])
          if idx < words.count &- 1 { prefixes.insert(phraseKey) }
        }
        if let existing = phrases[phraseKey] {
          if value > existing { phrases[phraseKey] = value }
        } else {
          phrases[phraseKey] = value
        }
      }
      return (phrases, prefixes)
    }
    func buildNew() -> CompactPhraseTable {
      var b = CompactPhraseTable.Builder(expectedPhrases: lines.count + 1, expectedBlobBytes: utf8Count)
      for (words, value) in lines {
        b.beginPhrase()
        for w in words { b.appendWord(w) }
        b.commitPhrase(value: value)
      }
      return b.build()
    }

    func nanos(_ body: () -> Void) -> Double {
      let t = DispatchTime.now().uptimeNanoseconds
      body()
      return Double(DispatchTime.now().uptimeNanoseconds - t)
    }

    var buildOldMs: [Double] = [], buildNewMs: [Double] = []
    var old = buildOld()
    var new = buildNew()
    for _ in 0..<7 {
      buildOldMs.append(nanos { old = buildOld() } / 1e6)
      buildNewMs.append(nanos { new = buildNew() } / 1e6)
    }

    // Khoá tra: mọi cụm thứ 5 (trúng), cụm đảo thứ tự (phần lớn trượt), tiền tố, và tiền tố giả.
    var phraseKeys: [String] = [], prefixKeys: [String] = []
    for (i, l) in lines.enumerated() where i % 5 == 0 {
      phraseKeys.append(l.words.joined(separator: " "))
      phraseKeys.append(l.words.reversed().joined(separator: " "))
      prefixKeys.append(l.words[0])
      prefixKeys.append(l.words.dropFirst().joined(separator: " "))
    }
    var sink = 0
    var lookOldNs: [Double] = [], lookNewNs: [Double] = [], lookMappedNs: [Double] = []
    let mapped = AutocorrectDictionary.bundledPhraseTable() ?? new
    let n = Double(phraseKeys.count + prefixKeys.count)
    for _ in 0..<9 {
      lookMappedNs.append(nanos {
        for k in phraseKeys { sink &+= mapped.value(forKey: k) ?? 0 }
        for k in prefixKeys where mapped.containsPrefix(k) { sink &+= 1 }
      } / n)
      lookOldNs.append(nanos {
        for k in phraseKeys { sink &+= old.0[k] ?? 0 }
        for k in prefixKeys where old.1.contains(k) { sink &+= 1 }
      } / n)
      lookNewNs.append(nanos {
        for k in phraseKeys { sink &+= new.value(forKey: k) ?? 0 }
        for k in prefixKeys where new.containsPrefix(k) { sink &+= 1 }
      } / n)
    }
    XCTAssertGreaterThan(sink, 0)
    func med(_ a: [Double]) -> Double { a.sorted()[a.count / 2] }
    let report = String(
      format: """
      # A/B bảng cụm trong cùng tiến trình (%d dòng, trung vị)
      dựng: cũ %.1f ms, mới %.1f ms (%+.0f%%)
      tra:  cũ %.0f ns, mới %.0f ns mỗi lần (%+.0f%%), %d khoá cụm + %d khoá tiền tố
      tra bảng ánh xạ autocorrect-phrases.bin: %.0f ns mỗi lần (%+.0f%% so với cũ)%@

      """,
      lines.count, med(buildOldMs), med(buildNewMs), 100 * (med(buildNewMs) / med(buildOldMs) - 1),
      med(lookOldNs), med(lookNewNs), 100 * (med(lookNewNs) / med(lookOldNs) - 1),
      phraseKeys.count, prefixKeys.count,
      med(lookMappedNs), 100 * (med(lookMappedNs) / med(lookOldNs) - 1),
      mapped.isMapped ? "" : " (KHÔNG ánh xạ được, đo bảng dựng)")
    print(report)
    if let h = FileHandle(forWritingAtPath: Self.outputPath) {
      h.seekToEndOfFile()
      h.write(report.data(using: .utf8)!)
      h.closeFile()
    } else {
      try report.write(toFile: Self.outputPath, atomically: true, encoding: .utf8)
    }
  }
}
