import Defaults
import XCTest

@testable import VKeyCore
@testable import vkey

/// Bộ ĐO tự sửa theo THÓI QUEN CÁ NHÂN (không xác nhận số liệu): lấy mô hình `meaningful-usage.json`
/// thật của một máy (bản chép, KHÔNG nằm trong repo), dựng ca từ các cụm điểm cao nhất của chính nó,
/// tiêm lỗi gõ vào âm tiết cuối rồi chạy MỖI ca hai chế độ: thói quen TẮT (`PersonalUsage.empty`) và
/// BẬT (`MeaningfulUsageModel.personalUsage()` như app dựng). Chỉ chạy khi cả hai biến có mặt:
///
///     TEST_RUNNER_VKEY_MEASURE=1 \
///     TEST_RUNNER_VKEY_PERSONAL_MODEL=/đường/tới/meaningful-usage.json \
///     TEST_RUNNER_VKEY_PERSONAL_LABEL=mac \
///     xcodebuild -project vkey.xcodeproj -scheme vkey -destination 'platform=macOS' \
///       -derivedDataPath /tmp/vkey-dd -only-testing:vkeyTests/TypoPersonalMeasurementTests test \
///       CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO
///
/// `VKEY_PERSONAL_LABEL` (mặc định "personal") đặt tên tệp ra: `/tmp/vkey-typo-personal-measure-<nhãn>.txt`
/// (bảng + ca đổi kết quả giữa hai chế độ) và `/tmp/vkey-typo-personal-cases-<nhãn>.tsv` (MỌI ca).
/// `VKEY_PERSONAL_PHRASES` = số cụm tối đa (mặc định 400). Cả hai tệp ra chứa chữ của mô hình nên
/// chỉ ở `/tmp`, không đưa vào repo / bản tin.
///
/// Chế độ LỆCH (đo HẠI): `TEST_RUNNER_VKEY_PERSONAL_HABIT_MODEL=<meaningful-usage.json của máy khác>`
/// — ca vẫn dựng từ `VKEY_PERSONAL_MODEL` (máy A) nhưng thói quen BẬT nạp từ mô hình máy B. Ca dựng từ
/// chính mô hình nạp vào thiên cao (thói quen luôn "biết" cụm đang xét); khi lệch, thói quen chỉ đúng
/// chỗ hai máy trùng nhau, nên số sai + keep-cụm bị đổi ở chế độ BẬT phải không tăng so với TẮT. Thiếu
/// biến thì dùng cùng mô hình như cũ. Đặt nhãn riêng (vd `mac-ca-air-tq`) để không đè tệp ra.
///
/// Cách chạy một ca: gõ các âm tiết ngữ cảnh bằng Space thật qua `InputProcessor` (thống kê tắt, nên
/// `TypoCorrector.Lookup.current` có thói quen rỗng), rồi gõ phím thô của âm tiết cuối và hỏi
/// `CommitPolicy.evaluate` với `Lookup` có `personal` thay bằng thói quen thử — cùng chỗ và cùng
/// cách `RealWordHabitCorrectionTests` thay thống kê thật. Không bật `statisticsEnabled` nên không có
/// gì bị ghi vào thống kê. Chế độ TẮT được đối chiếu với `MeasurementTyping.runSingle` (đường gõ đầy
/// đủ, Space thật) và báo số ca lệch.
///
/// Ca: cụm 2–4 âm tiết (sắp theo điểm giảm dần rồi theo chữ, mọi âm tiết có trong từ điển tự sửa và
/// gõ lại đúng bằng phím Telex chuẩn); ngữ cảnh = các âm tiết trước, từ xét = âm tiết cuối. Lỗi tiêm
/// bằng `TypoInjection` (mọi `Kind`, hai vị trí tất định mỗi loại), cộng `keep-cụm` (gõ đúng, không
/// được đổi). Phân loại như bộ đo tổng hợp: đúng · bỏ sót · sai · chữ có thật · không hợp lệ.
final class TypoPersonalMeasurementTests: XCTestCase {
  private static let defaultPhrases = 400
  private static let variantsPerKind = 2
  private static let maxChangedListed = 150
  private static let keepKind = "keep-cụm"

  private var snapshot: PinnedDefaults?
  private var modelURL: URL!
  /// Mô hình nạp thói quen (chế độ lệch); `nil` = cùng `modelURL`.
  private var habitModelURL: URL?
  private var label = "personal"

  override func setUpWithError() throws {
    try super.setUpWithError()
    try MeasurementTyping.requireMeasureEnabled()
    let env = ProcessInfo.processInfo.environment
    guard let path = env["VKEY_PERSONAL_MODEL"], !path.isEmpty else {
      throw XCTSkip("Cần TEST_RUNNER_VKEY_PERSONAL_MODEL=<đường tới meaningful-usage.json>")
    }
    modelURL = URL(fileURLWithPath: path)
    if let l = env["VKEY_PERSONAL_LABEL"], !l.isEmpty { label = l }
    if let h = env["VKEY_PERSONAL_HABIT_MODEL"], !h.isEmpty { habitModelURL = URL(fileURLWithPath: h) }
    snapshot = MeasurementTyping.applyMeasurementDefaults()
  }

  override func tearDown() {
    snapshot?.restore()
    snapshot = nil
    super.tearDown()
  }

  // MARK: - Ca

  private struct PCase {
    let kind: String
    let context: [String]  // phím thô từng âm tiết ngữ cảnh
    let raw: String  // phím thô âm tiết đang xét
    let phrase: String  // cụm gốc (chữ), để tra / liệt kê
    let expected: String  // âm tiết cuối (NFC)
    var isKeep: Bool { kind == TypoPersonalMeasurementTests.keepKind }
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

  private struct Outcome {
    let rawTyped: String
    let final: String
    let isReal: Bool
  }

  // MARK: - Gõ một ca

  private func final(of action: CommitAction?, rawTyped: String) -> String {
    switch action {
    case .some(.replace(let w)): return w.precomposedStringWithCanonicalMapping
    case .some(.restoreRaw(let s)): return s.precomposedStringWithCanonicalMapping
    default: return rawTyped
    }
  }

  /// Gõ ngữ cảnh + `raw` rồi hỏi quyết định xuống từ với thói quen `personal`.
  private func run(_ c: PCase, personal: PersonalUsage) -> Outcome {
    let p = InputProcessor(method: .Telex)
    p.newWord()
    for word in c.context {
      for ch in word { p.push(char: ch) }
      MeasurementTyping.pressSpace(p)
    }
    _ = EventSimulator.drainRecordedOutputForTests()
    p.newWord(keepContext: true)
    for ch in c.raw { p.push(char: ch) }
    let rawTyped = p.transformed.precomposedStringWithCanonicalMapping
    let isReal = TypingEnvironment.current.isRealSyllable(rawTyped.lowercased())
    let evaluation = CommitPolicy.evaluate(
      word: p.wordBuffer, method: .Telex, env: .current, leftContext: p.leftContext.words,
      typoSuppressed: false, engine: SpellDecisionEngine.shared, config: .currentFromDefaults,
      exceptions: TypoCorrectionExceptions.current,
      lookup: {
        var table = TypoCorrector.Lookup.current
        table.personal = personal
        return table
      },
      autoApplySuggestion: { HotPathFlags.current.autoApplyHighConfidenceSuggestion },
      isEnglishWord: { LexiconManager.shared.isKnownEnglish($0) })
    return Outcome(rawTyped: rawTyped, final: final(of: evaluation?.action, rawTyped: rawTyped), isReal: isReal)
  }

  private func classify(_ c: PCase, _ o: Outcome) -> Verdict {
    if c.isKeep { return o.final == c.expected ? .kept : .changed }
    if o.rawTyped == c.expected { return .invalid }
    if o.final == c.expected { return .correct }
    if o.final == o.rawTyped || o.final == c.raw { return o.isReal ? .realWord : .missed }
    return .wrong
  }

  // MARK: - Dựng ca từ mô hình

  /// Phím Telex chuẩn của `syllable` nếu gõ lại đúng ra `syllable`, `nil` nếu không.
  private func roundTripKeys(_ syllable: String, cache: inout [String: TypoInjection.Keyed?]) -> TypoInjection.Keyed? {
    if let hit = cache[syllable] { return hit }
    let keyed = TypoInjection.encode(syllable, method: .Telex)
    let p = InputProcessor(method: .Telex)
    p.newWord()
    for ch in keyed.keys { p.push(char: ch) }
    let ok = p.transformed.precomposedStringWithCanonicalMapping == syllable
    p.newWord()
    let result: TypoInjection.Keyed? = ok ? keyed : nil
    cache[syllable] = result
    return result
  }

  private func buildCases(model: MeaningfulUsageModel, limit: Int) -> (cases: [PCase], phrases: Int) {
    let dictionary = AutocorrectDictionary.shared
    var cache: [String: TypoInjection.Keyed?] = [:]
    let ranked = model.phrases.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
    var cases: [PCase] = []
    var used = 0
    for (phrase, _) in ranked {
      if used >= limit { break }
      let syllables = phrase.split(separator: " ").map { String($0).precomposedStringWithCanonicalMapping }
      guard (2...4).contains(syllables.count),
        syllables.allSatisfy({ s in
          !s.isEmpty && s.allSatisfy { $0.isLetter } && s == s.lowercased()
            && dictionary.frequency(s) > TypoCorrector.floorFrequency
        })
      else { continue }
      let keyed = syllables.map { roundTripKeys($0, cache: &cache) }
      guard keyed.allSatisfy({ $0 != nil }), let last = keyed.last!, let target = syllables.last else { continue }
      let ctx = keyed.dropLast().map { String($0!.keys) }
      let index = used
      used += 1
      for kind in TypoInjection.Kind.allCases {
        guard let first = TypoInjection.inject(kind, into: last, seed: index) else { continue }
        cases.append(PCase(kind: kind.rawValue, context: ctx, raw: first, phrase: phrase, expected: target))
        var extra = 0
        for t in 0..<8 where extra < Self.variantsPerKind - 1 {
          if let second = TypoInjection.inject(kind, into: last, seed: index * 7 + 3 + t), second != first {
            cases.append(PCase(kind: kind.rawValue, context: ctx, raw: second, phrase: phrase, expected: target))
            extra += 1
          }
        }
      }
      cases.append(
        PCase(kind: Self.keepKind, context: ctx, raw: String(last.keys), phrase: phrase, expected: target))
    }
    return (cases, used)
  }

  // MARK: - Test

  func testMeasurePersonalTypoQuality() throws {
    let started = CFAbsoluteTimeGetCurrent()
    let data = try Data(contentsOf: modelURL)
    let model = try JSONDecoder().decode(MeaningfulUsageModel.self, from: data)
    let habitSource: String
    let habit: PersonalUsage
    if let habitModelURL, habitModelURL.standardizedFileURL != modelURL.standardizedFileURL {
      let habitModel = try JSONDecoder().decode(MeaningfulUsageModel.self, from: Data(contentsOf: habitModelURL))
      habit = habitModel.personalUsage()
      habitSource = "LỆCH: thói quen từ \(habitModelURL.lastPathComponent) ở \(habitModelURL.deletingLastPathComponent().lastPathComponent)"
    } else {
      habit = model.personalUsage()
      habitSource = "cùng mô hình"
    }
    let limit =
      ProcessInfo.processInfo.environment["VKEY_PERSONAL_PHRASES"].flatMap(Int.init) ?? Self.defaultPhrases
    let (cases, phraseCount) = buildCases(model: model, limit: limit)
    XCTAssertFalse(cases.isEmpty, "mô hình không cho cụm hợp lệ nào")
    print("[typo-personal \(label)] \(phraseCount) cụm → \(cases.count) ca, thói quen \(habit.words.count) chữ / \(habit.phrases.count) cụm")

    struct Record {
      let c: PCase
      let off: Outcome
      let on: Outcome
      let offVerdict: Verdict
      let onVerdict: Verdict
    }
    var records: [Record] = []
    records.reserveCapacity(cases.count)
    var offMismatch = 0
    var mismatchExamples: [String] = []
    var lastTick = CFAbsoluteTimeGetCurrent()
    for (n, c) in cases.enumerated() {
      let off = run(c, personal: .empty)
      let on = run(c, personal: habit)
      // Đối chiếu chế độ TẮT với đường gõ đầy đủ.
      let full = MeasurementTyping.runSingle(method: .Telex, context: c.context, raw: c.raw)
      if full.final != off.final {
        offMismatch += 1
        if mismatchExamples.count < 10 {
          mismatchExamples.append("\(c.context.joined(separator: " ")) | \(c.raw): bản nhanh \"\(off.final)\", đầy đủ \"\(full.final)\"")
        }
      }
      records.append(Record(c: c, off: off, on: on, offVerdict: classify(c, off), onVerdict: classify(c, on)))
      if CFAbsoluteTimeGetCurrent() - lastTick > 30 {
        lastTick = CFAbsoluteTimeGetCurrent()
        print("[typo-personal \(label)] \(n + 1)/\(cases.count) ca, \(Int(lastTick - started)) s")
      }
    }
    let elapsed = CFAbsoluteTimeGetCurrent() - started

    // Bảng.
    func pad(_ s: String, _ w: Int) -> String { s.padding(toLength: w, withPad: " ", startingAt: 0) }
    func pct(_ x: Int, _ of: Int) -> String {
      of == 0 ? "-" : String(format: "%.1f%%", Double(x) * 100 / Double(of))
    }
    let fixVerdicts: [Verdict] = [.correct, .missed, .wrong, .realWord, .invalid]
    func fixRow(_ name: String, _ m: [Verdict: Int]) -> String {
      let valid = (m[.correct] ?? 0) + (m[.missed] ?? 0) + (m[.wrong] ?? 0)
      return pad(name, 12) + fixVerdicts.map { pad(String(m[$0] ?? 0), 13) }.joined() + pad(String(valid), 9)
        + pad(pct(m[.correct] ?? 0, valid), 9) + pad(pct(m[.missed] ?? 0, valid), 9) + pct(m[.wrong] ?? 0, valid)
    }
    let kinds = TypoInjection.Kind.allCases.map(\.rawValue)
    func table(_ pick: (Record) -> Verdict) -> [String] {
      var byKind: [String: [Verdict: Int]] = [:]
      for r in records { byKind[r.c.kind, default: [:]][pick(r), default: 0] += 1 }
      var lines = [
        pad("loại", 12) + fixVerdicts.map { pad($0.rawValue, 13) }.joined() + pad("hợp lệ", 9) + pad("%đúng", 9)
          + pad("%bỏ sót", 9) + "%sai"
      ]
      var total: [Verdict: Int] = [:]
      for k in kinds {
        let m = byKind[k] ?? [:]
        lines.append(fixRow(k, m))
        for (v, n) in m { total[v, default: 0] += n }
      }
      lines.append(fixRow("TỔNG", total))
      let keep = byKind[Self.keepKind] ?? [:]
      lines.append(
        "\(Self.keepKind): giữ \(keep[.kept] ?? 0), đổi \(keep[.changed] ?? 0) / \((keep[.kept] ?? 0) + (keep[.changed] ?? 0))")
      return lines
    }

    var lines: [String] = []
    lines.append(
      "Bộ đo tự sửa cá nhân [\(label)] — \(phraseCount) cụm, \(cases.count) ca (\(cases.filter { !$0.isKeep }.count) lỗi + "
        + "\(cases.filter(\.isKeep).count) keep-cụm), thói quen \(habit.words.count) chữ / \(habit.phrases.count) cụm, "
        + "\(String(format: "%.1f", elapsed)) s")
    lines.append("thói quen: \(habitSource)")
    lines.append("hợp lệ = đúng + bỏ sót + sai (chữ có thật và không hợp lệ không tính); % trên hợp lệ")
    lines.append("")
    lines.append("== Thói quen TẮT (PersonalUsage.empty) ==")
    lines.append(contentsOf: table { $0.offVerdict })
    lines.append("")
    lines.append("== Thói quen BẬT (MeaningfulUsageModel.personalUsage(), \(habitSource)) ==")
    lines.append(contentsOf: table { $0.onVerdict })
    lines.append("")
    lines.append("Đối chiếu chế độ TẮT với InputProcessor đầy đủ: lệch \(offMismatch) / \(cases.count) ca")
    lines.append(contentsOf: mismatchExamples.map { "  " + $0 })

    // Chuyển trạng thái tắt → bật.
    let changed = records.filter { $0.off.final != $0.on.final }
    var transitions: [String: Int] = [:]
    for r in changed { transitions["\(r.offVerdict.rawValue) → \(r.onVerdict.rawValue)", default: 0] += 1 }
    lines.append("")
    lines.append("Ca đổi kết quả giữa hai chế độ: \(changed.count) / \(records.count)")
    for (k, v) in transitions.sorted(by: { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }) {
      lines.append("  \(k): \(v)")
    }
    let regress = changed.filter {
      ($0.offVerdict == .correct || $0.offVerdict == .kept) && $0.onVerdict != .correct && $0.onVerdict != .kept
    }
    let gain = changed.filter {
      $0.onVerdict == .correct && $0.offVerdict != .correct
    }
    lines.append("  lợi (thành đúng): \(gain.count) · hại (đang đúng/giữ, thành sai/đổi/bỏ sót): \(regress.count)")
    // Chỉ số hại chính (cốt cho chế độ lệch): sai + keep-cụm bị đổi, bật so với tắt.
    let harmOff = records.filter { $0.offVerdict == .wrong || $0.offVerdict == .changed }.count
    let harmOn = records.filter { $0.onVerdict == .wrong || $0.onVerdict == .changed }.count
    lines.append("  HẠI (sai + keep-cụm đổi): tắt \(harmOff) · bật \(harmOn)\(harmOn > harmOff ? "  ← TĂNG" : "")")
    lines.append("")
    lines.append("Liệt kê ca đổi (tối đa \(Self.maxChangedListed); đủ trong tệp tsv):")
    for r in changed.prefix(Self.maxChangedListed) {
      let ctx = r.c.context.isEmpty ? "" : r.c.context.joined(separator: " ") + " | "
      lines.append(
        "  [\(r.c.kind)] \(ctx)\(r.c.raw) → mong \"\(r.c.expected)\": tắt \"\(r.off.final)\" (\(r.offVerdict.rawValue)), "
          + "bật \"\(r.on.final)\" (\(r.onVerdict.rawValue)) · cụm \"\(r.c.phrase)\"")
    }

    let report = lines.joined(separator: "\n") + "\n"
    print("[typo-personal-measure \(label)]\n" + report)
    try report.write(
      toFile: MeasurementTyping.outputPath("vkey-typo-personal-measure-\(label).txt"), atomically: true, encoding: .utf8)

    // Tệp ca: MỌI ca.
    var tsv = ["#loại\tngữ_cảnh_phím\tphím_thô\tmong\tchữ_thô\ttắt\tbật\tkq_tắt\tkq_bật\tcụm"]
    for r in records {
      tsv.append(
        [
          r.c.kind, r.c.context.joined(separator: " "), r.c.raw, r.c.expected, r.off.rawTyped, r.off.final,
          r.on.final, r.offVerdict.rawValue, r.onVerdict.rawValue, r.c.phrase,
        ].joined(separator: "\t"))
    }
    try (tsv.joined(separator: "\n") + "\n").write(
      toFile: MeasurementTyping.outputPath("vkey-typo-personal-cases-\(label).tsv"), atomically: true, encoding: .utf8)
  }
}
