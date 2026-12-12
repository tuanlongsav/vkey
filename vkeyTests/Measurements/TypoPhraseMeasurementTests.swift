import Defaults
import XCTest

@testable import VKeyCore
@testable import vkey

/// Bộ ĐO (không phải bộ kiểm) chất lượng tự sửa CÓ NGỮ CẢNH CỤM: chỉ chạy khi
/// `TEST_RUNNER_VKEY_MEASURE=1`, in bảng ra stdout và ghi `/tmp/vkey-typo-phrase-measure.txt`.
/// Không xác nhận số liệu — số đo để so trước / sau các bước đổi xếp hạng (loại sửa mới,
/// phân cụm thay `LeftContext`). Chỉ xác nhận fixture đọc được.
///
///     TEST_RUNNER_VKEY_MEASURE=1 xcodebuild -project vkey.xcodeproj -scheme vkey \
///       -destination 'platform=macOS' -derivedDataPath /tmp/vkey-dd-b1 \
///       -only-testing:vkeyTests/TypoPhraseMeasurementTests test \
///       CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO
///
/// Mỗi ca (`Fixtures/typo-phrases.tsv`): một `InputProcessor` mới; gõ lần lượt từng từ ngữ cảnh
/// (phím thô) kết bằng Space thật (`handleEvent`), rồi gõ `raw` + Space; chữ cuối là từ cuối trên
/// "màn hình" dựng lại từ các lần phát phím đã ghi (`EventSimulator.drainRecordedOutputForTests`).
///
/// Phân loại:
///  - `đúng`      : ca cần đổi, ra đúng `expected` và khác chữ gõ ra thô;
///  - `giữ đúng`  : ca `keep`, ra đúng `expected`;
///  - `sai`       : ca cần đổi, ra chữ khác `expected` (và khác chữ thô / phím thô);
///  - `bỏ sót`    : ca cần đổi, không đổi (còn chữ gõ ra thô hoặc trả phím thô);
///  - `sửa nhầm`  : ca `keep`, ra chữ khác `expected`;
///  - `không hợp lệ`: ca cần đổi mà chữ gõ ra thô đã trùng `expected` hoặc đã là âm tiết thật
///    (nhãn fixture sai; không tính vào tỉ lệ).
///
/// Ca sửa ngược (`retro`, `retrokeep`): từ ngữ cảnh CUỐI là từ trước gõ hỏng, `expected` là HAI
/// từ cuối mong đợi ("làm việc"); màn hình dựng lại cả dòng (theo trục NFC/NFD của từng lần
/// phát) và so hai từ cuối. `retro` không hợp lệ khi từ trước gõ ra đã là âm tiết thật; bỏ sót
/// khi từ trước còn nguyên.
final class TypoPhraseMeasurementTests: XCTestCase {
  private static let fixtureURL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()  // Measurements/
    .appendingPathComponent("../Fixtures/typo-phrases.tsv")
    .standardizedFileURL
  private static var outputPath: String { MeasurementTyping.outputPath("vkey-typo-phrase-measure.txt") }
  private static let spaceKey: UInt16 = 49
  private static let categories = [
    "repeat", "initial", "mark", "adjacent", "overlap", "keep", "retro", "retrokeep",
  ]
  /// Ca THẬT (nhật ký tự sửa và ⌫ hoàn tác thật, chỉ phím thô từng chữ): báo riêng, KHÔNG cộng
  /// vào các dòng TỔNG / tóm tắt của ca dựng sẵn để số nền cũ so được. `real` = sửa được đúng,
  /// `realkeep` = phải giữ chữ thô; `realctx` / `realkeepctx` = cùng ca nhưng gõ sau một chữ Việt
  /// trung tính (đường sửa có ngữ cảnh trái).
  private static let realCategories = ["real", "realkeep", "realctx", "realkeepctx"]
  /// Ca KHÔNG được đổi.
  private static let keepCategories: Set<String> = ["keep", "retrokeep", "realkeep", "realkeepctx"]
  private static func isRetro(_ category: String) -> Bool { category.hasPrefix("retro") }

  private var snapshot: PinnedDefaults?

  override func setUpWithError() throws {
    try super.setUpWithError()
    try MeasurementTyping.requireMeasureEnabled()
    // Mặc định của sản phẩm (cùng cấu hình TypingGoldenTests / SyllableMeasurementTests); tín
    // hiệu cá nhân (thống kê thật của máy), macro người dùng tắt để số đo tất định. Ghim ở miền
    // tạm của tiến trình, dùng chung với hai bộ đo kia (xem `applyMeasurementDefaults`).
    snapshot = MeasurementTyping.applyMeasurementDefaults()
  }

  override func tearDown() {
    snapshot?.restore()
    snapshot = nil
    super.tearDown()
  }

  // MARK: - Fixture

  private struct Case {
    let method: TypingMethods
    let context: [String]
    let raw: String
    let expected: String
    let category: String
    var label: String {
      let ctx = context.isEmpty ? "" : context.joined(separator: " ") + " | "
      return "\(method == .VNI ? "vni" : "telex") \(ctx)\(raw) → \(expected)"
    }
  }

  private func loadCases() throws -> [Case] {
    let text = try String(contentsOf: Self.fixtureURL, encoding: .utf8)
    var cases: [Case] = []
    for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
      if line.hasPrefix("#") { continue }
      let cols = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
      guard cols.count >= 5 else { throw XCTSkip("Dòng fixture hỏng: \(line)") }
      let method: TypingMethods = cols[0] == "vni" ? .VNI : .Telex
      let ctx = cols[1].split(separator: " ").map(String.init)
      cases.append(Case(
        method: method, context: ctx, raw: cols[2],
        expected: cols[3].precomposedStringWithCanonicalMapping, category: cols[4]))
    }
    return cases
  }

  // MARK: - Gõ một ca

  /// `true` khi Space đi tiếp tới app (vkey không thay gì).
  @discardableResult
  private func pressSpace(_ p: InputProcessor) -> Bool {
    let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(Self.spaceKey), keyDown: true)!
    event.flags = []
    return p.handleEvent(event: event) != nil
  }

  /// Dựng lại chữ trên màn hình từ các lần phát phím đã ghi, bắt đầu từ `shown`.
  private func apply(_ output: [EventSimulator.RecordedOutput], to shown: String) -> String {
    var screen = Array(shown.precomposedStringWithCanonicalMapping)
    for entry in output {
      switch entry {
      case .replacement(let bs, let text, _, _):
        screen.removeLast(min(bs, screen.count))
        screen.append(contentsOf: text.precomposedStringWithCanonicalMapping)
      case .backspace(let n):
        screen.removeLast(min(n, screen.count))
      case .optionBackspace:
        screen.removeAll()
      case .string(let s):
        screen.append(contentsOf: s.precomposedStringWithCanonicalMapping)
      }
    }
    return String(screen).trimmingCharacters(in: .whitespaces).precomposedStringWithCanonicalMapping
  }

  private struct Outcome {
    let rawTyped: String  // chữ gõ ra thô (chưa xuống từ); ca sửa ngược: từ trước như đã hiện
    let final: String  // chữ cuối trên màn hình sau Space; ca sửa ngược: hai từ cuối
    let rawTypedIsRealSyllable: Bool
    var leftContext: [String] = []  // `leftContext.words` ngay trước khi gõ từ đang xét (ca không sửa ngược)
  }

  /// Gõ cả dòng, dựng lại màn hình (NFD, cắt theo trục của từng lần phát).
  private func runRetro(_ c: Case) -> Outcome {
    let p = InputProcessor(method: c.method)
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
    var prevTyped = ""
    var prevIsReal = false
    for word in c.context + [c.raw] {
      for ch in word { p.push(char: ch) }
      let typed = p.transformed.precomposedStringWithCanonicalMapping
      if word == c.context.last {
        prevTyped = typed
        prevIsReal = TypingEnvironment.current.isRealSyllable(typed.lowercased())
      }
      screen += typed.decomposedStringWithCanonicalMapping
      _ = EventSimulator.drainRecordedOutputForTests()
      let passed = pressSpace(p)
      apply(EventSimulator.drainRecordedOutputForTests())
      if passed { screen += " " }
    }
    let words = nfc().split(separator: " ").map(String.init)
    return Outcome(
      rawTyped: prevTyped, final: words.suffix(2).joined(separator: " "),
      rawTypedIsRealSyllable: prevIsReal)
  }

  private func run(_ c: Case) -> Outcome {
    if Self.isRetro(c.category) { return runRetro(c) }
    let p = InputProcessor(method: c.method)
    p.newWord()
    for word in c.context {
      for ch in word { p.push(char: ch) }
      pressSpace(p)
    }
    _ = EventSimulator.drainRecordedOutputForTests()
    let leftContext = p.leftContext.words
    for ch in c.raw { p.push(char: ch) }
    let rawTyped = p.transformed.precomposedStringWithCanonicalMapping
    let isReal = TypingEnvironment.current.isRealSyllable(rawTyped.lowercased())
    pressSpace(p)
    let output = EventSimulator.drainRecordedOutputForTests()
    return Outcome(
      rawTyped: rawTyped, final: apply(output, to: rawTyped), rawTypedIsRealSyllable: isReal,
      leftContext: leftContext)
  }

  /// Chẩn đoán xếp hạng của ca không phải sửa ngược: `isConfident`, `originalIsWord` và 4 ứng
  /// viên đầu dạng `chữ(edit, score, confidenceScore, context)`.
  private func diagnostic(_ c: Case, _ o: Outcome) -> String? {
    if Self.isRetro(c.category) { return nil }
    let result = CommitPolicy.typoRanking(
      rawInput: c.raw, method: c.method, env: .current, leftContext: o.leftContext,
      lookup: { .current }
    ).value()
    func f(_ x: Double) -> String { String(format: "%.2f", x) }
    let cands = result.candidates.prefix(4).map { cand -> String in
      let conf = cand.confidenceScore.map(f) ?? "nil"
      return "\(cand.word)(\(cand.edit), \(f(cand.score)), \(conf), \(cand.context))"
    }
    return "isConfident=\(result.isConfident) originalIsWord=\(result.originalIsWord) "
      + "leftContext=\(o.leftContext) ứng viên: " + (cands.isEmpty ? "(không có)" : cands.joined(separator: "; "))
  }

  // MARK: - Phân loại

  private enum Verdict: String, CaseIterable {
    case correct = "đúng"
    case keptRight = "giữ đúng"
    case wrong = "sai"
    case missed = "bỏ sót"
    case falseFix = "sửa nhầm"
    case invalid = "không hợp lệ"
  }

  private func classify(_ c: Case, _ o: Outcome) -> Verdict {
    if Self.keepCategories.contains(c.category) {
      return o.final == c.expected ? .keptRight : .falseFix
    }
    if Self.isRetro(c.category) {
      let expectedPrev = c.expected.split(separator: " ").first.map(String.init) ?? ""
      if o.rawTyped == expectedPrev || o.rawTypedIsRealSyllable { return .invalid }
      if o.final == c.expected { return .correct }
      let finalPrev = o.final.split(separator: " ").first.map(String.init) ?? ""
      if finalPrev == o.rawTyped || finalPrev == c.context.last { return .missed }
      return .wrong
    }
    if o.rawTyped == c.expected || o.rawTypedIsRealSyllable { return .invalid }
    if o.final == c.expected { return .correct }
    if o.final == o.rawTyped || o.final == c.raw { return .missed }
    return .wrong
  }

  // MARK: - Test

  func testMeasureTypoPhraseQuality() throws {
    let cases = try loadCases()
    XCTAssertGreaterThanOrEqual(cases.count, 100, "fixture typo-phrases.tsv phải có ≥ 100 ca")

    var counts: [String: [Verdict: Int]] = [:]
    var examples: [Verdict: [String]] = [:]
    var realDetail: [String] = []
    for c in cases {
      let o = run(c)
      let v = classify(c, o)
      counts[c.category, default: [:]][v, default: 0] += 1
      if Self.realCategories.contains(c.category) {
        var text = "\(c.category.padding(toLength: 13, withPad: " ", startingAt: 0))"
          + "\(c.raw.padding(toLength: 14, withPad: " ", startingAt: 0)) mong \(c.expected.padding(toLength: 8, withPad: " ", startingAt: 0))"
          + " thô \"\(o.rawTyped)\" ra \"\(o.final)\" → \(v.rawValue)"
        if v != .correct && v != .keptRight, let d = diagnostic(c, o) { text += "\n      chẩn đoán: " + d }
        realDetail.append(text)
        continue
      }
      if v == .wrong || v == .missed || v == .falseFix || v == .invalid {
        var text = "\(c.label)   [thô \"\(o.rawTyped)\", ra \"\(o.final)\", loại \(c.category)]"
        if let d = diagnostic(c, o) { text += "\n      chẩn đoán: " + d }
        examples[v, default: []].append(text)
      }
    }

    let verdicts = Verdict.allCases
    func row(_ name: String, _ get: (Verdict) -> Int) -> String {
      let cells = verdicts.map { String(get($0)) }
      let valid = cellsTotal(verdicts.filter { $0 != .invalid }.map(get))
      return name.padding(toLength: 13, withPad: " ", startingAt: 0)
        + cells.map { $0.padding(toLength: 13, withPad: " ", startingAt: 0) }.joined()
        + String(valid)
    }
    func cellsTotal(_ xs: [Int]) -> Int { xs.reduce(0, +) }

    var lines: [String] = []
    lines.append("Bộ đo tự sửa theo cụm — \(cases.count) ca (\(cases.filter { $0.method == .VNI }.count) VNI)")
    lines.append(
      "loại".padding(toLength: 13, withPad: " ", startingAt: 0)
        + verdicts.map { $0.rawValue.padding(toLength: 13, withPad: " ", startingAt: 0) }.joined() + "hợp lệ")
    var total: [Verdict: Int] = [:]
    for cat in Self.categories {
      let m = counts[cat] ?? [:]
      lines.append(row(cat) { m[$0] ?? 0 })
      for (k, v) in m { total[k, default: 0] += v }
    }
    lines.append(row("TỔNG") { total[$0] ?? 0 })
    lines.append("")
    lines.append("Ca THẬT (không cộng vào TỔNG ở trên):")
    var realTotal: [Verdict: Int] = [:]
    for cat in Self.realCategories {
      let m = counts[cat] ?? [:]
      lines.append(row(cat) { m[$0] ?? 0 })
      for (k, v) in m { realTotal[k, default: 0] += v }
    }
    lines.append(row("TỔNG thật") { realTotal[$0] ?? 0 })

    func summary(_ name: String, _ cats: [String]) -> String {
      let needFix = cats.filter { !Self.keepCategories.contains($0) }
      let keep = cats.filter { Self.keepCategories.contains($0) }
      func sum(_ cs: [String], _ v: Verdict) -> Int { cs.reduce(0) { $0 + (counts[$1]?[v] ?? 0) } }
      return "\(name): đúng \(sum(needFix, .correct)), sai \(sum(needFix, .wrong)), "
        + "bỏ sót \(sum(needFix, .missed)). Ca giữ: giữ đúng \(sum(keep, .keptRight)), "
        + "sửa nhầm \(sum(keep, .falseFix))."
    }
    lines.append("")
    lines.append(summary("Ca cần đổi", Self.categories))
    lines.append(summary("Không tính sửa ngược", Self.categories.filter { !Self.isRetro($0) }))
    lines.append(summary("Ca thật", Self.realCategories))

    if !realDetail.isEmpty {
      lines.append("")
      lines.append("Ca THẬT chi tiết (\(realDetail.count)):")
      lines.append(contentsOf: realDetail.map { "  " + $0 })
    }

    for v in [Verdict.wrong, .missed, .falseFix, .invalid] {
      guard let ex = examples[v], !ex.isEmpty else { continue }
      lines.append("")
      lines.append("Ca \(v.rawValue) (\(ex.count), đủ):")
      lines.append(contentsOf: ex.map { "  " + $0 })
    }

    let report = lines.joined(separator: "\n") + "\n"
    print("[typo-phrase-measure]\n" + report)
    try report.write(toFile: Self.outputPath, atomically: true, encoding: .utf8)
  }
}
