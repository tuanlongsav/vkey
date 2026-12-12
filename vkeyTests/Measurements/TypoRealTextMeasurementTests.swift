import XCTest

@testable import VKeyCore
@testable import vkey

/// Bộ ĐO tự sửa lỗi gõ trên CÂU THẬT (báo chí, UD_Vietnamese-VTB, CC BY-SA 4.0) thay vì cụm có sẵn
/// trong từ điển: trọng tài độc lập cho các thay đổi chấm điểm tự sửa (mô hình cặp âm tiết đếm trên
/// Wikipedia, nên không dùng câu Wikipedia ở đây). Chỉ chạy khi `TEST_RUNNER_VKEY_MEASURE=1`.
///
///     TEST_RUNNER_VKEY_MEASURE=1 xcodebuild -project vkey.xcodeproj -scheme vkey \
///       -destination 'platform=macOS' -derivedDataPath /tmp/vkey-dd-real \
///       -only-testing:vkeyTests/TypoRealTextMeasurementTests test \
///       CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO
///
/// Biến môi trường (tiền tố `TEST_RUNNER_`): `VKEY_MEASURE_SENTENCES` = số câu (mặc định 2000).
/// Ra: `/tmp/vkey-typo-real-measure.txt` (bảng + ví dụ) và `/tmp/vkey-typo-real-cases.tsv` (MỌI ca,
/// thứ tự cố định để `diff` trước / sau).
///
/// Mỗi câu (đã chữ thường hoá) tách thành các ĐOẠN liên tiếp gồm âm tiết tiếng Việt thật; dấu câu,
/// số, từ không phải âm tiết là chỗ ngắt. Âm tiết đích chỉ lấy âm tiết vốn viết thường trong câu gốc
/// (bỏ tên riêng) và có tần suất > 100 trong `autocorrect-syllables.tsv`.
/// - sửa xuôi: một vị trí j ≥ 1 theo chỉ số câu; ngữ cảnh = tối đa 3 âm tiết ngay trước trong đoạn;
///   mỗi `Kind` tiêm lỗi vào âm tiết j (logic chung `TypoInjection`).
/// - sửa ngược: lỗi ở âm tiết j-1, âm tiết j gõ đúng, ngữ cảnh trước đó tối đa 2 âm tiết.
/// - `keep-câu`: gõ ĐÚNG cả từng đoạn (mỗi âm tiết rồi Space thật), đếm âm tiết trên màn hình khác
///   chữ đúng. Đây là tập quan trọng nhất: sửa nhầm chữ người dùng gõ đúng.
/// Phân loại y như bộ tổng hợp: đúng · bỏ sót · sai · chữ có thật · không hợp lệ.
final class TypoRealTextMeasurementTests: XCTestCase {
  private static var measurePath: String { MeasurementTyping.outputPath("vkey-typo-real-measure.txt") }
  private static var casesPath: String { MeasurementTyping.outputPath("vkey-typo-real-cases.tsv") }
  private static let defaultSentences = 2000
  private static let minSyllableFrequency = 100
  private static let maxWrongExamples = 30
  private static let maxKeepExamples = 30
  private static let keepKind = "keep-câu"

  private var snapshot: PinnedDefaults?

  override func setUpWithError() throws {
    try super.setUpWithError()
    try MeasurementTyping.requireMeasureEnabled()
    snapshot = MeasurementTyping.applyMeasurementDefaults()
  }

  override func tearDown() {
    snapshot?.restore()
    snapshot = nil
    super.tearDown()
  }

  // MARK: - Nguồn dữ liệu

  private static let repoURL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()  // Measurements/
    .deletingLastPathComponent()  // vkeyTests/
    .deletingLastPathComponent()  // gốc repo

  private func syllableFrequencies() throws -> [String: Int] {
    let url = Self.repoURL.appendingPathComponent("vkey/Resources/autocorrect-syllables.tsv")
    let text = try String(contentsOf: url, encoding: .utf8)
    var freq: [String: Int] = [:]
    for line in text.split(separator: "\n", omittingEmptySubsequences: true) where !line.hasPrefix("#") {
      let cols = line.split(separator: "\t", omittingEmptySubsequences: false)
      guard cols.count >= 2, let f = Int(cols[1]) else { continue }
      freq[String(cols[0]).precomposedStringWithCanonicalMapping.lowercased()] = f
    }
    return freq
  }

  private func loadSentences(limit: Int) throws -> [String] {
    let url = Self.repoURL.appendingPathComponent("vkeyTests/Fixtures/real-sentences.txt")
    let text = try String(contentsOf: url, encoding: .utf8)
    let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
      .filter { !$0.hasPrefix("#") }
      .map { String($0).precomposedStringWithCanonicalMapping }
    return Array(lines.prefix(limit))
  }

  /// Một đoạn liên tiếp các âm tiết tiếng Việt thật trong một câu.
  private struct Segment {
    var words: [String] = []  // chữ thường, NFC
    var eligible: [Bool] = []  // viết thường trong câu gốc và tần suất > 100
  }

  /// Báo chí VTB đặt dấu thanh kiểu cũ (`hóa`, `tùy`, `khỏe`); vkey mặc định kiểu mới (`hoá`, `tuỳ`,
  /// `khoẻ`). Đổi chữ đích về kiểu mới để đo tự sửa không lẫn với khác biệt kiểu đặt dấu: chỉ áp
  /// cho vần mở kết `oa` / `oe` / `uy` mà dấu đang ở chữ đầu (không sau `q`).
  static func newStyleTone(_ word: String) -> String {
    var scalars = Array(word.precomposedStringWithCanonicalMapping.decomposedStringWithCanonicalMapping.unicodeScalars)
    let tones: Set<UInt32> = [0x0300, 0x0301, 0x0309, 0x0303, 0x0323]
    guard scalars.count >= 3 else { return word }
    let n = scalars.count
    let (a, tone, b) = (scalars[n - 3], scalars[n - 2], scalars[n - 1])
    guard tones.contains(tone.value) else { return word }
    let isOldStyle = (a == "o" && (b == "a" || b == "e")) || (a == "u" && b == "y")
    guard isOldStyle else { return word }
    if a == "u", n >= 4, scalars[n - 4] == "q" { return word }
    scalars.swapAt(n - 2, n - 1)  // a, b, tone: dấu chuyển sang chữ sau
    var view = String.UnicodeScalarView()
    view.append(contentsOf: scalars)
    return String(view).precomposedStringWithCanonicalMapping
  }

  private func segments(of sentence: String, freq: [String: Int]) -> [Segment] {
    var result: [Segment] = []
    var current = Segment()
    func flush() {
      if !current.words.isEmpty { result.append(current) }
      current = Segment()
    }
    let env = TypingEnvironment.current
    for token in sentence.split(separator: " ").map(String.init) {
      let lower = token.lowercased()
      let isSyllable = !lower.isEmpty && lower.allSatisfy { $0.isLetter } && env.isRealSyllable(lower)
      guard isSyllable else {
        flush()
        continue
      }
      let word = Self.newStyleTone(lower)
      current.words.append(word)
      current.eligible.append(
        token == lower && max(freq[lower] ?? 0, freq[word] ?? 0) > Self.minSyllableFrequency)
    }
    flush()
    return result
  }

  // MARK: - Ca

  private struct RealCase {
    let method: TypingMethods
    let kind: String
    let sentence: Int
    let contextWords: [String]  // chữ thật của ngữ cảnh (để in ví dụ)
    let context: [String]  // phím thô của từng từ ngữ cảnh
    let raw: String  // phím thô của từ đang xét
    let expected: String  // một từ; ca sửa ngược: "w1 w2"
    var isRetro: Bool { kind.hasPrefix("retro-") }
    var methodName: String { method == .VNI ? "vni" : "telex" }
  }

  private enum Verdict: String, CaseIterable {
    case correct = "đúng"
    case missed = "bỏ sót"
    case wrong = "sai"
    case realWord = "chữ có thật"
    case invalid = "không hợp lệ"
    case kept = "giữ"
    case changed = "đổi"
  }

  private func classify(_ c: RealCase, _ o: MeasurementTyping.Outcome) -> Verdict {
    if c.isRetro {
      let expectedPrev = c.expected.split(separator: " ").first.map(String.init) ?? ""
      if o.rawTyped == expectedPrev { return .invalid }
      if o.rawTypedIsRealSyllable { return .realWord }
      if o.final == c.expected { return .correct }
      let finalPrev = o.final.split(separator: " ").first.map(String.init) ?? ""
      if finalPrev == o.rawTyped || finalPrev == c.context.last { return .missed }
      return .wrong
    }
    if o.rawTyped == c.expected { return .invalid }
    if o.rawTypedIsRealSyllable { return .realWord }
    if o.final == c.expected { return .correct }
    if o.final == o.rawTyped || o.final == c.raw { return .missed }
    return .wrong
  }

  private struct Record {
    let c: RealCase
    let outcome: MeasurementTyping.Outcome
    let verdict: Verdict
  }

  private func method(forSentence i: Int) -> TypingMethods { i % 5 == 4 ? .VNI : .Telex }

  private func buildCases(sentences: [String], freq: [String: Int]) -> (cases: [RealCase], segs: [(Int, Segment)]) {
    var cases: [RealCase] = []
    var allSegments: [(Int, Segment)] = []
    for (si, sentence) in sentences.enumerated() {
      let segs = segments(of: sentence, freq: freq)
      for s in segs { allSegments.append((si, s)) }
      let method = method(forSentence: si)
      func keys(_ w: String) -> String { String(TypoInjection.encode(w, method: method).keys) }

      // Sửa xuôi.
      var forward: [(seg: Int, j: Int)] = []
      var backward: [(seg: Int, j: Int)] = []
      for (gi, s) in segs.enumerated() {
        for j in s.words.indices where j >= 1 {
          if s.eligible[j] { forward.append((gi, j)) }
          if s.eligible[j - 1] { backward.append((gi, j)) }
        }
      }
      if !forward.isEmpty {
        let (gi, j) = forward[si % forward.count]
        let s = segs[gi]
        let ctxWords = Array(s.words[max(0, j - 3)..<j])
        let target = TypoInjection.encode(s.words[j], method: method)
        for kind in TypoInjection.Kind.allCases {
          guard let bad = TypoInjection.inject(kind, into: target, seed: si) else { continue }
          cases.append(
            RealCase(
              method: method, kind: kind.rawValue, sentence: si, contextWords: ctxWords,
              context: ctxWords.map(keys), raw: bad, expected: s.words[j]))
        }
      }
      // Sửa ngược.
      if !backward.isEmpty {
        let (gi, j) = backward[(si * 7 + 3) % backward.count]
        let s = segs[gi]
        let ctxWords = Array(s.words[max(0, j - 3)..<(j - 1)])
        let prev = TypoInjection.encode(s.words[j - 1], method: method)
        for kind in TypoInjection.Kind.allCases {
          guard let bad = TypoInjection.inject(kind, into: prev, seed: si) else { continue }
          cases.append(
            RealCase(
              method: method, kind: "retro-" + kind.rawValue, sentence: si, contextWords: ctxWords,
              context: ctxWords.map(keys) + [bad], raw: keys(s.words[j]),
              expected: s.words[j - 1] + " " + s.words[j]))
        }
      }
    }
    return (cases, allSegments)
  }

  // MARK: - Gõ đúng cả đoạn (keep-câu)

  /// Gõ lần lượt `words` (phím chuẩn, mỗi từ kết bằng Space thật) rồi dựng lại cả dòng như
  /// `MeasurementTyping.runRetro` (theo trục NFC/NFD của từng lần phát); trả các từ trên màn hình.
  private func typeSegment(method: TypingMethods, words: [String]) -> [String] {
    let p = InputProcessor(method: method)
    p.newWord()
    var screen = ""
    func nfc() -> String { screen.precomposedStringWithCanonicalMapping }
    func apply(_ output: [EventSimulator.RecordedOutput]) {
      for entry in output {
        switch entry {
        case .replacement(let bs, let text, _, let usesNFC):
          if usesNFC {
            var chars = Array(nfc())
            chars.removeLast(min(bs, chars.count))
            screen = (String(chars) + text).decomposedStringWithCanonicalMapping
          } else {
            var scalars = String.UnicodeScalarView(screen.unicodeScalars)
            scalars.removeLast(min(bs, scalars.count))
            screen = (String(scalars) + text).decomposedStringWithCanonicalMapping
          }
        case .backspace(let n):
          var chars = Array(nfc())
          chars.removeLast(min(n, chars.count))
          screen = String(chars).decomposedStringWithCanonicalMapping
        case .optionBackspace:
          var chars = Array(nfc())
          while let last = chars.last, last != " " { chars.removeLast() }
          screen = String(chars).decomposedStringWithCanonicalMapping
        case .string(let text):
          screen += text.decomposedStringWithCanonicalMapping
        }
      }
    }
    for word in words {
      let keys = String(TypoInjection.encode(word, method: method).keys)
      for ch in keys { p.push(char: ch) }
      screen += p.transformed.decomposedStringWithCanonicalMapping
      _ = EventSimulator.drainRecordedOutputForTests()
      let passed = pressSpace(p)
      apply(EventSimulator.drainRecordedOutputForTests())
      if passed { screen += " " }
    }
    return nfc().split(separator: " ").map(String.init)
  }

  private func pressSpace(_ p: InputProcessor) -> Bool { MeasurementTyping.pressSpace(p) }

  // MARK: - Test

  func testMeasureRealTextTypoQuality() throws {
    let started = CFAbsoluteTimeGetCurrent()
    let count =
      ProcessInfo.processInfo.environment["VKEY_MEASURE_SENTENCES"].flatMap(Int.init) ?? Self.defaultSentences
    let sentences = try loadSentences(limit: count)
    XCTAssertFalse(sentences.isEmpty, "không đọc được câu nào từ real-sentences.txt")
    let freq = try syllableFrequencies()
    let built = buildCases(sentences: sentences, freq: freq)
    let totalSyllables = built.segs.reduce(0) { $0 + $1.1.words.count }
    print(
      "[typo-real] \(sentences.count) câu → \(built.cases.count) ca sửa + \(built.segs.count) đoạn keep-câu "
        + "(\(totalSyllables) âm tiết)")

    var records: [Record] = []
    records.reserveCapacity(built.cases.count)
    var lastTick = CFAbsoluteTimeGetCurrent()
    for (n, c) in built.cases.enumerated() {
      let outcome =
        c.isRetro
        ? MeasurementTyping.runRetro(method: c.method, context: c.context, raw: c.raw)
        : MeasurementTyping.runSingle(method: c.method, context: c.context, raw: c.raw)
      records.append(Record(c: c, outcome: outcome, verdict: classify(c, outcome)))
      if CFAbsoluteTimeGetCurrent() - lastTick > 30 {
        lastTick = CFAbsoluteTimeGetCurrent()
        print("[typo-real] \(n + 1)/\(built.cases.count) ca, \(Int(lastTick - started)) s")
      }
    }

    // keep-câu.
    struct KeepSegment {
      let sentence: Int
      let method: TypingMethods
      let words: [String]
      let screen: [String]
      /// Chỉ số các âm tiết trên màn hình khác chữ đúng (kể cả âm tiết thiếu / thừa).
      let changedIndices: [Int]
    }
    var keeps: [KeepSegment] = []
    keeps.reserveCapacity(built.segs.count)
    for (si, seg) in built.segs {
      let m = method(forSentence: si)
      let screen = typeSegment(method: m, words: seg.words)
      var changed: [Int] = []
      for i in 0..<max(screen.count, seg.words.count) {
        let got = i < screen.count ? screen[i] : nil
        let want = i < seg.words.count ? seg.words[i] : nil
        if got != want { changed.append(i) }
      }
      keeps.append(KeepSegment(sentence: si, method: m, words: seg.words, screen: screen, changedIndices: changed))
      if CFAbsoluteTimeGetCurrent() - lastTick > 30 {
        lastTick = CFAbsoluteTimeGetCurrent()
        print("[typo-real] keep-câu \(keeps.count)/\(built.segs.count) đoạn, \(Int(lastTick - started)) s")
      }
    }
    let elapsed = CFAbsoluteTimeGetCurrent() - started
    let keepChanged = keeps.reduce(0) { $0 + $1.changedIndices.count }
    let keepSegmentsChanged = keeps.filter { !$0.changedIndices.isEmpty }.count

    // Bảng theo loại.
    var byKind: [String: [Verdict: Int]] = [:]
    var byMethod: [String: [Verdict: Int]] = [:]
    for r in records {
      byKind[r.c.kind, default: [:]][r.verdict, default: 0] += 1
      byMethod[r.c.methodName, default: [:]][r.verdict, default: 0] += 1
    }
    func pad(_ s: String, _ w: Int) -> String { s.padding(toLength: w, withPad: " ", startingAt: 0) }
    func pct(_ x: Int, _ of: Int) -> String {
      of == 0 ? "-" : String(format: "%.1f%%", Double(x) * 100 / Double(of))
    }
    let fixVerdicts: [Verdict] = [.correct, .missed, .wrong, .realWord, .invalid]
    func fixRow(_ name: String, _ m: [Verdict: Int]) -> String {
      let valid = (m[.correct] ?? 0) + (m[.missed] ?? 0) + (m[.wrong] ?? 0)
      return pad(name, 18) + fixVerdicts.map { pad(String(m[$0] ?? 0), 13) }.joined() + pad(String(valid), 9)
        + pad(pct(m[.correct] ?? 0, valid), 9) + pad(pct(m[.missed] ?? 0, valid), 9) + pct(m[.wrong] ?? 0, valid)
    }
    func merge(_ keys: [String], from src: [String: [Verdict: Int]]) -> [Verdict: Int] {
      var total: [Verdict: Int] = [:]
      for k in keys { for (v, c) in src[k] ?? [:] { total[v, default: 0] += c } }
      return total
    }

    let singleKinds = TypoInjection.Kind.allCases.map(\.rawValue)
    let retroKinds = TypoInjection.Kind.allCases.map { "retro-" + $0.rawValue }
    var lines: [String] = []
    lines.append(
      "Bộ đo câu thật (UD_Vietnamese-VTB) — \(sentences.count) câu, \(records.count) ca sửa + "
        + "\(keeps.count) đoạn keep-câu (\(totalSyllables) âm tiết), \(String(format: "%.1f", elapsed)) s")
    lines.append(
      "hợp lệ = đúng + bỏ sót + sai (chữ có thật và không hợp lệ không tính); % trên hợp lệ")
    lines.append(
      pad("loại", 18) + fixVerdicts.map { pad($0.rawValue, 13) }.joined() + pad("hợp lệ", 9) + pad("%đúng", 9)
        + pad("%bỏ sót", 9) + "%sai")
    for k in singleKinds + retroKinds { lines.append(fixRow(k, byKind[k] ?? [:])) }
    lines.append(fixRow("TỔNG sửa xuôi", merge(singleKinds, from: byKind)))
    lines.append(fixRow("TỔNG sửa ngược", merge(retroKinds, from: byKind)))
    lines.append(fixRow("TỔNG", merge(singleKinds + retroKinds, from: byKind)))
    lines.append(fixRow("  riêng telex", byMethod["telex"] ?? [:]))
    lines.append(fixRow("  riêng vni", byMethod["vni"] ?? [:]))
    lines.append("")
    lines.append(
      "\(Self.keepKind): âm tiết bị đổi \(keepChanged) / \(totalSyllables) (\(pct(keepChanged, totalSyllables))), "
        + "\(keepSegmentsChanged) / \(keeps.count) đoạn có chữ bị đổi")
    let realChanged = records.filter {
      $0.verdict == .realWord && $0.outcome.final != $0.outcome.rawTyped && !$0.c.isRetro
    }.count
    let realTotal = records.filter { $0.verdict == .realWord && !$0.c.isRetro }.count
    lines.append("chữ có thật (sửa xuôi) bị đổi chữ cuối: \(realChanged) / \(realTotal)")

    // Ví dụ keep-câu: câu rút gọn quanh chỗ đổi | đúng → ra.
    var shown = 0
    var keepLines: [String] = []
    outer: for k in keeps {
      for i in k.changedIndices {
        guard i < k.words.count else { continue }
        let lo = max(0, i - 3)
        let hi = min(k.words.count, i + 4)
        let snippet = k.words[lo..<hi].joined(separator: " ")
        let got = i < k.screen.count ? k.screen[i] : "(mất)"
        keepLines.append("  \(k.method == .VNI ? "vni" : "telex") \(snippet) | \(k.words[i]) → \(got)")
        shown += 1
        if shown >= Self.maxKeepExamples { break outer }
      }
    }
    if !keepLines.isEmpty {
      lines.append("")
      lines.append("\(Self.keepKind) bị đổi (in \(keepLines.count) đầu trên \(keepChanged)):")
      lines.append(contentsOf: keepLines)
    }

    for kind in singleKinds + retroKinds {
      let wrongs = records.filter { $0.c.kind == kind && $0.verdict == .wrong }
      guard !wrongs.isEmpty else { continue }
      lines.append("")
      lines.append("Ca sai — \(kind) (\(wrongs.count), in \(min(wrongs.count, Self.maxWrongExamples)) đầu):")
      for r in wrongs.prefix(Self.maxWrongExamples) {
        lines.append(
          "  \(r.c.methodName) #\(r.c.sentence) \(r.c.contextWords.joined(separator: " ")) | \(r.c.raw) → "
            + "\(r.c.expected)   [thô \"\(r.outcome.rawTyped)\", ra \"\(r.outcome.final)\"]")
      }
    }
    let report = lines.joined(separator: "\n") + "\n"
    print("[typo-real-measure]\n" + report)
    try report.write(toFile: Self.measurePath, atomically: true, encoding: .utf8)

    // Mọi ca, thứ tự cố định.
    var tsv = "method\tkind\tsentence\tcontext\traw\texpected\trawTyped\tfinal\tverdict\n"
    for r in records {
      tsv +=
        [
          r.c.methodName, r.c.kind, String(r.c.sentence), r.c.context.joined(separator: " "), r.c.raw,
          r.c.expected, r.outcome.rawTyped, r.outcome.final, r.verdict.rawValue,
        ].joined(separator: "\t") + "\n"
    }
    for k in keeps {
      tsv +=
        [
          k.method == .VNI ? "vni" : "telex", Self.keepKind, String(k.sentence), "", "",
          k.words.joined(separator: " "), "", k.screen.joined(separator: " "),
          k.changedIndices.isEmpty ? Verdict.kept.rawValue : Verdict.changed.rawValue,
        ].joined(separator: "\t") + "\n"
    }
    try tsv.write(toFile: Self.casesPath, atomically: true, encoding: .utf8)
    print("[typo-real] xong \(records.count) ca + \(keeps.count) đoạn trong \(String(format: "%.1f", elapsed)) s")
  }
}
