import XCTest

@testable import VKeyCore
@testable import vkey

/// Bộ ĐO tổng hợp (không xác nhận số liệu) cho tự sửa lỗi gõ: sinh tất định hàng chục nghìn
/// ca từ `autocorrect-phrases.txt` + `autocorrect-syllables.tsv`, tiêm MỘT lỗi vào phím từ cuối
/// của cụm hai âm tiết (hoặc từ đầu, nhánh sửa ngược) và đo bao nhiêu ca được sửa về đúng từ.
/// Chỉ chạy khi `TEST_RUNNER_VKEY_MEASURE=1`.
///
///     TEST_RUNNER_VKEY_MEASURE=1 xcodebuild -project vkey.xcodeproj -scheme vkey \
///       -destination 'platform=macOS' -derivedDataPath /tmp/vkey-dd-b1 \
///       -only-testing:vkeyTests/TypoSyntheticMeasurementTests test \
///       CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO
///
/// Biến môi trường (qua tiền tố `TEST_RUNNER_`): `VKEY_MEASURE_PHRASES` = số cụm (mặc định 1000).
/// Ra: `/tmp/vkey-typo-synth-measure.txt` (bảng + 30 ví dụ `sai` đầu mỗi loại) và
/// `/tmp/vkey-typo-synth-cases.tsv` (MỌI ca, thứ tự sinh cố định để `diff` trước / sau).
///
/// Phân loại: `đúng` · `bỏ sót` (còn chữ gõ ra thô / phím thô) · `sai` (ra chữ khác) ·
/// `chữ có thật` (chữ gõ ra thô là âm tiết thật khác mong đợi, theo thiết kế không sửa) ·
/// `không hợp lệ` (chữ gõ ra thô đã bằng mong đợi). Hai tập không được đổi: `keep-phrase`
/// (cụm gõ đúng, từ cuối phải giữ nguyên) và `keep-english` (từ Anh gõ Telex sau ngữ cảnh Việt).
final class TypoSyntheticMeasurementTests: XCTestCase {
  private static let measurePath = "/tmp/vkey-typo-synth-measure.txt"
  private static let casesPath = "/tmp/vkey-typo-synth-cases.tsv"
  private static let defaultPhrases = 1000
  private static let retroPhrases = 300
  /// Lỗi lặp phím trên từ KHÔNG ghép cụm với từ trước (ngữ cảnh lấy từ cụm khác): đo nguy cơ
  /// "sửa thêm dấu theo cụm" khi bản bỏ phím lặp mới đúng là chữ người gõ muốn. Báo riêng,
  /// không cộng vào các dòng TỔNG.
  private static let dupNoPhraseKind = "dup-lạc-cụm"
  private static let minSyllableFrequency = 100
  private static let maxWrongExamples = 30
  /// Chữ viết tắt hay gặp khi chat (3+ phím; ngắn hơn không bao giờ bị tự sửa), gõ sau một từ
  /// Việt: phải giữ nguyên.
  private static let abbreviations = [
    "mng", "bnh", "hqua", "hnay", "tgian", "lquan", "nma", "ntn", "khg", "nchung", "nhma", "bjo",
    "bgio", "tnao", "ktra", "tgia", "vde", "vdu", "cty", "ctrinh", "qtrong", "qly", "nvien",
    "svien", "hsinh", "gvien", "dthoai", "sdt", "stk", "ncl", "mik", "trc", "nhg", "kbt", "kco",
    "cgi", "lsao", "tsao", "dky", "tky", "pban", "tphcm", "ubnd", "thpt", "cmnd", "hdan", "ttin",
  ]
  private static let englishContexts = [
    "cais", "mootj", "tooi", "lamf", "cuar", "cuoocj", "ngayf", "nuwowcs",
  ]

  private var snapshot: DefaultsSnapshot?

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

  private static let resourcesURL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()  // Measurements/
    .deletingLastPathComponent()  // vkeyTests/
    .deletingLastPathComponent()  // gốc repo
    .appendingPathComponent("vkey/Resources")

  private struct Phrase {
    let first: String
    let second: String
    let frequency: Int
  }

  private func readLines(_ name: String) throws -> [Substring] {
    let url = Self.resourcesURL.appendingPathComponent(name)
    let text = try String(contentsOf: url, encoding: .utf8)
    return text.split(separator: "\n", omittingEmptySubsequences: true)
  }

  private func isPlainSyllable(_ s: String) -> Bool {
    !s.isEmpty && s.allSatisfy { $0.isLetter }
  }

  /// Cụm đúng 2 âm tiết, cả hai có tần suất > 100 trong tsv, sắp theo tần suất giảm rồi theo chữ.
  private func loadPhrases(limit: Int) throws -> [Phrase] {
    var syllableFreq: [String: Int] = [:]
    for line in try readLines("autocorrect-syllables.tsv") where !line.hasPrefix("#") {
      let cols = line.split(separator: "\t", omittingEmptySubsequences: false)
      guard cols.count >= 2, let f = Int(cols[1]) else { continue }
      syllableFreq[String(cols[0]).precomposedStringWithCanonicalMapping.lowercased()] = f
    }
    var phrases: [Phrase] = []
    for line in try readLines("autocorrect-phrases.txt") where !line.hasPrefix("#") {
      let cols = line.split(separator: "\t", omittingEmptySubsequences: false)
      guard cols.count >= 2, let f = Int(cols[1]) else { continue }
      let words = cols[0].split(separator: " ").map {
        String($0).precomposedStringWithCanonicalMapping.lowercased()
      }
      guard words.count == 2, isPlainSyllable(words[0]), isPlainSyllable(words[1]),
        (syllableFreq[words[0]] ?? 0) > Self.minSyllableFrequency,
        (syllableFreq[words[1]] ?? 0) > Self.minSyllableFrequency
      else { continue }
      phrases.append(Phrase(first: words[0], second: words[1], frequency: f))
    }
    phrases.sort {
      if $0.frequency != $1.frequency { return $0.frequency > $1.frequency }
      return ($0.first + " " + $0.second) < ($1.first + " " + $1.second)
    }
    return Array(phrases.prefix(limit))
  }

  // MARK: - Mã hoá phím + tiêm lỗi

  private struct Keyed {
    let keys: [Character]
    let isMark: [Bool]
    var letterIndices: [Int] { keys.indices.filter { !isMark[$0] } }
    var markIndices: [Int] { keys.indices.filter { isMark[$0] } }
  }

  private func encode(_ syllable: String, method: TypingMethods) -> Keyed {
    let keys = Array(
      SyllableKeyEncoder.keys(for: syllable, variant: method == .VNI ? .vniStandard : .telexStandard))
    var marks = [Bool](repeating: false, count: keys.count)
    for i in keys.indices {
      if method == .VNI {
        marks[i] = keys[i].isNumber
      } else if keys[i] == "w" {
        marks[i] = true
      } else if i > 0, keys[i] == keys[i - 1], "aeod".contains(keys[i]) {
        marks[i] = true  // phím thứ hai của aa / ee / oo / dd
      } else if i == keys.count - 1, i > 0, "sfrxj".contains(keys[i]) {
        marks[i] = true  // phím thanh (Telex chuẩn: luôn ở cuối)
      }
    }
    return Keyed(keys: keys, isMark: marks)
  }

  private enum Kind: String, CaseIterable {
    case dup, omit, omitMark, swap, adjacent, extra, dupPlus
  }

  /// Tiêm một lỗi loại `kind`; vị trí chọn tất định theo `seed`. `nil` khi không áp dụng được.
  private func inject(_ kind: Kind, into k: Keyed, seed: Int) -> String? {
    let keys = k.keys
    let n = keys.count
    guard n > 0 else { return nil }
    var out: [Character]
    switch kind {
    case .dup:
      let i = seed % n
      out = keys
      out.insert(keys[i], at: i + 1)
    case .omit:
      let cand = k.letterIndices
      guard n > 1, !cand.isEmpty else { return nil }
      out = keys
      out.remove(at: cand[seed % cand.count])
    case .omitMark:
      let cand = k.markIndices
      guard n > 1, !cand.isEmpty else { return nil }
      out = keys
      out.remove(at: cand[seed % cand.count])
    case .swap:
      let cand = (0..<max(n - 1, 0)).filter { keys[$0] != keys[$0 + 1] }
      guard !cand.isEmpty else { return nil }
      let i = cand[seed % cand.count]
      out = keys
      out.swapAt(i, i + 1)
    case .adjacent:
      let cand = k.letterIndices.filter { !QwertyNeighbors.neighbors(of: keys[$0]).isEmpty }
      guard !cand.isEmpty else { return nil }
      let i = cand[seed % cand.count]
      let near = QwertyNeighbors.neighbors(of: keys[i])
      out = keys
      out[i] = near[(seed + i) % near.count]
    case .extra:
      let cand = k.letterIndices.filter { !QwertyNeighbors.neighbors(of: keys[$0]).isEmpty }
      guard !cand.isEmpty else { return nil }
      let i = cand[seed % cand.count]
      let near = QwertyNeighbors.neighbors(of: keys[i])
      out = keys
      out.insert(near[(seed + i) % near.count], at: i + 1)
    case .dupPlus:
      guard n >= 2 else { return nil }
      let dropCand = k.markIndices.isEmpty ? k.letterIndices : k.markIndices
      guard !dropCand.isEmpty else { return nil }
      let b = dropCand[(seed * 3 + 1) % dropCand.count]
      let others = keys.indices.filter { $0 != b }
      guard !others.isEmpty else { return nil }
      let a = others[seed % others.count]
      out = []
      for i in keys.indices {
        if i == b { continue }
        out.append(keys[i])
        if i == a { out.append(keys[i]) }
      }
    }
    guard !out.isEmpty, out != keys else { return nil }
    return String(out)
  }

  // MARK: - Ca

  private struct SynthCase {
    let method: TypingMethods
    let kind: String
    let context: [String]  // phím thô của từng từ ngữ cảnh
    let raw: String  // phím thô của từ đang xét
    let expected: String  // một từ; ca sửa ngược: "w1 w2"
    var isRetro: Bool { kind.hasPrefix("retro-") }
    var isKeep: Bool { kind.hasPrefix("keep-") }
    var methodName: String { method == .VNI ? "vni" : "telex" }
  }

  private func buildCases(phrases: [Phrase], isPhrase: ([String]) -> Bool) -> [SynthCase] {
    var cases: [SynthCase] = []
    for (i, phrase) in phrases.enumerated() {
      let method: TypingMethods = i % 5 == 4 ? .VNI : .Telex
      let w1 = encode(phrase.first, method: method)
      let w2 = encode(phrase.second, method: method)
      let ctx = String(w1.keys)
      let target = String(w2.keys)
      let expectedTail = phrase.second.precomposedStringWithCanonicalMapping
      // Lặp phím sau một từ không cùng cụm.
      let other = phrases[(i * 13 + 7) % phrases.count].first
      if other != phrase.first,
         !isPhrase([other.precomposedStringWithCanonicalMapping.lowercased(), expectedTail.lowercased()]),
         let bad = inject(.dup, into: w2, seed: i)
      {
        cases.append(
          SynthCase(
            method: method, kind: Self.dupNoPhraseKind, context: [String(encode(other, method: method).keys)],
            raw: bad, expected: expectedTail))
      }
      // Hai vị trí khác nhau cho mỗi (cụm, loại lỗi).
      for kind in Kind.allCases {
        guard let first = inject(kind, into: w2, seed: i) else { continue }
        cases.append(
          SynthCase(
            method: method, kind: kind.rawValue, context: [ctx], raw: first, expected: expectedTail))
        for t in 0..<8 {
          if let second = inject(kind, into: w2, seed: (i * 7 + 3) + t), second != first {
            cases.append(
              SynthCase(
                method: method, kind: kind.rawValue, context: [ctx], raw: second, expected: expectedTail))
            break
          }
        }
      }
      // Giữ nguyên: cụm gõ đúng.
      cases.append(
        SynthCase(method: method, kind: "keep-phrase", context: [ctx], raw: target, expected: expectedTail))
      // Sửa ngược: lỗi ở từ trước, từ sau gõ đúng.
      if i < Self.retroPhrases {
        for kind in Kind.allCases {
          guard let bad = inject(kind, into: w1, seed: i) else { continue }
          cases.append(
            SynthCase(
              method: method, kind: "retro-" + kind.rawValue, context: [bad], raw: target,
              expected: phrase.first + " " + phrase.second))
        }
      }
    }
    return cases
  }

  private func buildAbbreviationCases() -> [SynthCase] {
    var cases: [SynthCase] = []
    for (i, abbr) in Self.abbreviations.enumerated() {
      for j in 0..<3 {
        let ctx = Self.englishContexts[(i * 3 + j) % Self.englishContexts.count]
        cases.append(SynthCase(method: .Telex, kind: "keep-viết-tắt", context: [ctx], raw: abbr, expected: abbr))
      }
    }
    return cases
  }

  private func buildEnglishCases() throws -> [SynthCase] {
    var cases: [SynthCase] = []
    var index = 0
    for line in try readLines("english-common.txt") where !line.hasPrefix("#") {
      let word = String(line).lowercased()
      guard !word.isEmpty, word.allSatisfy({ $0 >= "a" && $0 <= "z" }) else { continue }
      cases.append(
        SynthCase(
          method: .Telex, kind: "keep-english", context: [Self.englishContexts[index % Self.englishContexts.count]],
          raw: word, expected: word))
      index += 1
    }
    return cases
  }

  // MARK: - Phân loại

  private enum Verdict: String, CaseIterable {
    case correct = "đúng"
    case missed = "bỏ sót"
    case wrong = "sai"
    case realWord = "chữ có thật"
    case invalid = "không hợp lệ"
    case kept = "giữ"
    case changed = "đổi"
  }

  private func classify(_ c: SynthCase, _ o: MeasurementTyping.Outcome) -> Verdict {
    if c.isKeep { return o.final == c.expected ? .kept : .changed }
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
    let c: SynthCase
    let outcome: MeasurementTyping.Outcome
    let verdict: Verdict
  }

  // MARK: - Test

  func testMeasureSyntheticTypoQuality() throws {
    let started = CFAbsoluteTimeGetCurrent()
    let phraseCount =
      ProcessInfo.processInfo.environment["VKEY_MEASURE_PHRASES"].flatMap(Int.init) ?? Self.defaultPhrases
    let phrases = try loadPhrases(limit: phraseCount)
    XCTAssertFalse(phrases.isEmpty, "không đọc được cụm nào từ autocorrect-phrases.txt")

    let lookup = TypoCorrector.Lookup.current
    let phraseCases = buildCases(phrases: phrases, isPhrase: { lookup.phraseFrequency($0) > 0 })
    let englishCases = try buildEnglishCases() + buildAbbreviationCases()
    let all = phraseCases + englishCases
    print("[typo-synth] \(phrases.count) cụm → \(phraseCases.count) ca + \(englishCases.count) ca keep-english")

    var records: [Record] = []
    records.reserveCapacity(all.count)
    var lastTick = CFAbsoluteTimeGetCurrent()
    for (n, c) in all.enumerated() {
      let outcome =
        c.isRetro
        ? MeasurementTyping.runRetro(method: c.method, context: c.context, raw: c.raw)
        : MeasurementTyping.runSingle(method: c.method, context: c.context, raw: c.raw)
      records.append(Record(c: c, outcome: outcome, verdict: classify(c, outcome)))
      if CFAbsoluteTimeGetCurrent() - lastTick > 30 {
        lastTick = CFAbsoluteTimeGetCurrent()
        print("[typo-synth] \(n + 1)/\(all.count) ca, \(Int(lastTick - started)) s")
      }
    }
    let elapsed = CFAbsoluteTimeGetCurrent() - started

    // Bảng theo loại.
    let kindOrder =
      Kind.allCases.map(\.rawValue) + Kind.allCases.map { "retro-" + $0.rawValue }
      + [Self.dupNoPhraseKind, "keep-phrase", "keep-english", "keep-viết-tắt"]
    var byKind: [String: [Verdict: Int]] = [:]
    var byMethod: [String: [Verdict: Int]] = [:]
    for r in records {
      byKind[r.c.kind, default: [:]][r.verdict, default: 0] += 1
      if !r.c.isKeep, r.c.kind != Self.dupNoPhraseKind {
        byMethod[r.c.methodName, default: [:]][r.verdict, default: 0] += 1
      }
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

    var lines: [String] = []
    lines.append(
      "Bộ đo tổng hợp — \(phrases.count) cụm, \(all.count) ca (\(phraseCases.count) cụm + "
        + "\(englishCases.count) keep-english), \(String(format: "%.1f", elapsed)) s")
    lines.append(
      "hợp lệ = đúng + bỏ sót + sai (chữ có thật và không hợp lệ không tính); % trên hợp lệ")
    lines.append(
      pad("loại", 18) + fixVerdicts.map { pad($0.rawValue, 13) }.joined() + pad("hợp lệ", 9) + pad("%đúng", 9)
        + pad("%bỏ sót", 9) + "%sai")
    let singleKinds = Kind.allCases.map(\.rawValue)
    let retroKinds = Kind.allCases.map { "retro-" + $0.rawValue }
    for k in singleKinds + retroKinds { lines.append(fixRow(k, byKind[k] ?? [:])) }
    lines.append(fixRow("TỔNG sửa xuôi", merge(singleKinds, from: byKind)))
    lines.append(fixRow("TỔNG sửa ngược", merge(retroKinds, from: byKind)))
    lines.append(fixRow("TỔNG", merge(singleKinds + retroKinds, from: byKind)))
    lines.append(fixRow("  riêng telex", byMethod["telex"] ?? [:]))
    lines.append(fixRow("  riêng vni", byMethod["vni"] ?? [:]))
    lines.append(fixRow(Self.dupNoPhraseKind, byKind[Self.dupNoPhraseKind] ?? [:]))
    lines.append("")
    for k in ["keep-phrase", "keep-english", "keep-viết-tắt"] {
      let m = byKind[k] ?? [:]
      lines.append("\(k): giữ \(m[.kept] ?? 0), đổi \(m[.changed] ?? 0) / \((m[.kept] ?? 0) + (m[.changed] ?? 0))")
    }
    // Ca `chữ có thật` bị đổi dù theo thiết kế không sửa.
    let realChanged = records.filter {
      $0.verdict == .realWord && $0.outcome.final != $0.outcome.rawTyped && !$0.c.isRetro
    }.count
    let realTotal = records.filter { $0.verdict == .realWord && !$0.c.isRetro }.count
    lines.append("chữ có thật (sửa xuôi) bị đổi chữ cuối: \(realChanged) / \(realTotal)")
    let encoderMisses = byKind["keep-phrase"]?[.changed] ?? 0
    lines.append("(keep-phrase đổi \(encoderMisses) ca — gồm cả ca mã hoá phím không gõ lại đúng chữ)")

    for kind in kindOrder where !kind.hasPrefix("keep-") {
      let wrongs = records.filter { $0.c.kind == kind && $0.verdict == .wrong }
      guard !wrongs.isEmpty else { continue }
      lines.append("")
      lines.append("Ca sai — \(kind) (\(wrongs.count), in \(min(wrongs.count, Self.maxWrongExamples)) đầu):")
      for r in wrongs.prefix(Self.maxWrongExamples) {
        lines.append(
          "  \(r.c.methodName) \(r.c.context.joined(separator: " ")) | \(r.c.raw) → \(r.c.expected)"
            + "   [thô \"\(r.outcome.rawTyped)\", ra \"\(r.outcome.final)\"]")
      }
    }
    let abbrChanged = records.filter { $0.c.kind == "keep-viết-tắt" && $0.verdict == .changed }
    if !abbrChanged.isEmpty {
      lines.append("")
      lines.append("Viết tắt bị đổi (\(abbrChanged.count)):")
      for r in abbrChanged {
        lines.append("  \(r.c.context.joined(separator: " ")) | \(r.c.raw) → \(r.outcome.final)")
      }
    }
    let report = lines.joined(separator: "\n") + "\n"
    print("[typo-synth-measure]\n" + report)
    try report.write(toFile: Self.measurePath, atomically: true, encoding: .utf8)

    // Mọi ca, thứ tự sinh cố định.
    var tsv = "method\tkind\tcontext\traw\texpected\trawTyped\tfinal\tverdict\n"
    for r in records {
      tsv +=
        [
          r.c.methodName, r.c.kind, r.c.context.joined(separator: " "), r.c.raw, r.c.expected,
          r.outcome.rawTyped, r.outcome.final, r.verdict.rawValue,
        ].joined(separator: "\t") + "\n"
    }
    try tsv.write(toFile: Self.casesPath, atomically: true, encoding: .utf8)
    print("[typo-synth] xong \(all.count) ca trong \(String(format: "%.1f", elapsed)) s")
  }
}
