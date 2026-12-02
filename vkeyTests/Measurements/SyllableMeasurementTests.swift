import Defaults
import XCTest

@testable import VKeyCore
@testable import vkey

/// Bộ ĐO (không phải bộ kiểm): chỉ chạy khi `TEST_RUNNER_VKEY_MEASURE=1`, in số liệu ra
/// stdout và ghi `/tmp/vkey-measure.txt`. Không có xác nhận đúng/sai — số đo quyết định
/// phạm vi vá ở bước sau.
///
///     TEST_RUNNER_VKEY_MEASURE=1 xcodebuild -project vkey.xcodeproj -scheme vkey \
///       -destination 'platform=macOS' -derivedDataPath /tmp/vkey-dd-gd2-s1 \
///       -only-testing:vkeyTests/SyllableMeasurementTests test \
///       CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO
///
/// Số đo:
///  (1) % âm tiết gõ đúng theo thứ tự phím chuẩn (Telex + VNI);
///  (2) % gõ đúng khi đặt phím thanh / mũ-móc-trăng / đ ở MỌI vị trí sau nguyên âm đích,
///      gom theo lớp (loại phím × vị trí so với vần);
///  (3) tổ hợp phụ âm đầu × vần × thanh (lấy từ chính tập âm tiết) mà gõ Telex ra đúng chữ có
///      dấu, không recovery, nhưng `isRealSyllable` sai — gom theo lớp (nguồn "từ lạ" thật);
///  (4) chỗ gõ tới ≠ phát lại sau Backspace.
final class SyllableMeasurementTests: XCTestCase {
  private static let outputPath = "/tmp/vkey-measure.txt"
  private static let maxExamplesPerClass = 5
  private static let maxReplayExamples = 20

  private var snapshot: DefaultsSnapshot?

  override func setUpWithError() throws {
    try super.setUpWithError()
    guard ProcessInfo.processInfo.environment["VKEY_MEASURE"] == "1" else {
      throw XCTSkip("Bộ đo chỉ chạy khi TEST_RUNNER_VKEY_MEASURE=1")
    }
    // Cùng cấu hình với TypingGoldenTests (mặc định của sản phẩm, không dữ liệu cá nhân).
    snapshot = DefaultsSnapshot(
      .autoTypoCorrection, .newStyleTonePlacement, .freeMarkModeEnabled, .allowedZWJF,
      .spellCheckEnabled, .englishAutoRestoreEnabled, .restorePolicy, .useEnVnReference,
      .suggestionEnabled, .autoApplyHighConfidenceSuggestion, .personalDictionaryEnabled,
      .userAllowWords, .userDenyWords, .userKeepWords, .unknownSyllablePolicy)
    Defaults[.autoTypoCorrection] = true
    Defaults[.newStyleTonePlacement] = true
    Defaults[.freeMarkModeEnabled] = false
    Defaults[.allowedZWJF] = true
    Defaults[.spellCheckEnabled] = true
    Defaults[.englishAutoRestoreEnabled] = true
    Defaults[.restorePolicy] = .vietnameseFirst
    Defaults[.useEnVnReference] = true
    Defaults[.suggestionEnabled] = Defaults.Keys.suggestionEnabled.defaultValue
    Defaults[.autoApplyHighConfidenceSuggestion] = Defaults.Keys.autoApplyHighConfidenceSuggestion.defaultValue
    Defaults[.personalDictionaryEnabled] = Defaults.Keys.personalDictionaryEnabled.defaultValue
    Defaults[.userAllowWords] = []
    Defaults[.userDenyWords] = []
    Defaults[.userKeepWords] = []
    Defaults[.unknownSyllablePolicy] = .restoreRaw
  }

  override func tearDown() {
    snapshot?.restore()
    snapshot = nil
    super.tearDown()
  }

  // MARK: - Gõ một chuỗi

  private func type(_ keys: String, _ p: InputProcessor) -> String {
    p.newWord()
    for c in keys { p.push(char: c) }
    return p.transformed.precomposedStringWithCanonicalMapping
  }

  // MARK: - Phân rã âm tiết (độc lập với bảng của `TiengViet`, như `SyllableKeyEncoder`)

  private enum MarkKind: String { case circumflex = "mũ", breve = "trăng", horn = "móc", stroke = "đ" }

  private struct Letter {
    var base: Character
    var mark: MarkKind?
    var tone: Int?  // 0..4 = s f r x j
    var isVowel: Bool { "aeiouy".contains(base) }
  }

  private static let toneScalars: [UInt32: Int] = [0x0301: 0, 0x0300: 1, 0x0309: 2, 0x0303: 3, 0x0323: 4]

  private static func letters(of syllable: String) -> [Letter] {
    var out: [Letter] = []
    for scalar in syllable.decomposedStringWithCanonicalMapping.unicodeScalars {
      switch scalar.value {
      case 0x0302: out[out.count - 1].mark = .circumflex
      case 0x0306: out[out.count - 1].mark = .breve
      case 0x031B: out[out.count - 1].mark = .horn
      case let v where toneScalars[v] != nil: out[out.count - 1].tone = toneScalars[v]
      case 0x0111: out.append(Letter(base: "d", mark: .stroke))
      default: out.append(Letter(base: Character(scalar)))
      }
    }
    return out
  }

  private static func markKey(_ letter: Letter, telex: Bool) -> String {
    switch letter.mark {
    case .circumflex: return telex ? String(letter.base) : "6"
    case .breve: return telex ? "w" : "8"
    case .horn: return telex ? "w" : "7"
    case .stroke: return telex ? "d" : "9"
    case nil: return ""
    }
  }

  private static func toneKey(_ tone: Int, telex: Bool) -> String {
    telex ? String(Array("sfrxj")[tone]) : String(tone + 1)
  }

  // MARK: - (2) Phím di chuyển

  private enum Mover: Hashable {
    case tone
    case mark(MarkKind)

    var label: String {
      switch self {
      case .tone: return "thanh"
      case .mark(.stroke): return "đ"
      case .mark(let k): return k.rawValue
      }
    }
  }

  /// Một biến thể: phím `mover` của chữ `target` đặt sau chữ thứ `gap` (kể cả phím dấu nội tuyến của nó).
  private struct Placement {
    let keys: String
    let mover: Mover
    let positionClass: String
  }

  private static func positionClass(gap: Int, letters: [Letter]) -> String {
    let n = letters.count
    let lastVowel = letters.lastIndex(where: { $0.isVowel }) ?? -1
    if gap == n - 1 {
      return lastVowel == n - 1 ? "cuối từ (không phụ âm cuối)" : "sau phụ âm cuối"
    }
    if gap == lastVowel { return "sau nguyên âm cuối, trước phụ âm cuối" }
    if gap < lastVowel { return "giữa cụm nguyên âm" }
    return "giữa phụ âm cuối"
  }

  private static func placements(of syllable: String, telex: Bool) -> [Placement] {
    let ls = letters(of: syllable)
    var result: [Placement] = []

    func build(moveMarkOf markIndex: Int?, moveTone: Bool, gap: Int) -> String {
      var out = ""
      for (i, l) in ls.enumerated() {
        out.append(l.base)
        if l.mark != nil, i != markIndex { out += markKey(l, telex: telex) }
        if i == gap {
          if let m = markIndex { out += markKey(ls[m], telex: telex) }
          if moveTone, let t = ls.compactMap(\.tone).first { out += toneKey(t, telex: telex) }
        }
      }
      if !moveTone, let t = ls.compactMap(\.tone).first { out += toneKey(t, telex: telex) }
      return out
    }

    // Phím thanh: mọi khe từ chữ mang thanh trở về sau.
    if let toneIdx = ls.firstIndex(where: { $0.tone != nil }) {
      for gap in toneIdx..<ls.count {
        result.append(
          Placement(
            keys: build(moveMarkOf: nil, moveTone: true, gap: gap), mover: .tone,
            positionClass: positionClass(gap: gap, letters: ls)))
      }
    }
    // Phím mũ / móc / trăng / đ: mọi khe SAU chữ mang dấu (khe tại chính nó là dạng chuẩn).
    for (idx, l) in ls.enumerated() {
      guard let kind = l.mark else { continue }
      for gap in idx..<ls.count where gap > idx {
        // Phím dấu đặt ngay sau chữ kế có CÙNG phím dấu (ươ: `ww` / `77`) tự huỷ nhau — tách lớp riêng
        // để không lẫn với lỗi vị trí thật.
        let cancels =
          gap == idx + 1 && ls[gap].mark != nil && markKey(ls[gap], telex: telex) == markKey(l, telex: telex)
        result.append(
          Placement(
            keys: build(moveMarkOf: idx, moveTone: false, gap: gap), mover: .mark(kind),
            positionClass: cancels ? "phím trùng kề nhau (ww / 77 tự huỷ)" : positionClass(gap: gap, letters: ls)))
      }
    }
    return result
  }

  // MARK: - Thống kê

  private struct Tally {
    var total = 0
    var correct = 0
    var examples: [String] = []
    mutating func add(ok: Bool, example: @autoclosure () -> String) {
      total += 1
      if ok {
        correct += 1
      } else if examples.count < SyllableMeasurementTests.maxExamplesPerClass {
        examples.append(example())
      }
    }
  }

  private static func pct(_ a: Int, _ b: Int) -> String {
    b == 0 ? "n/a" : String(format: "%.2f%%", 100.0 * Double(a) / Double(b))
  }

  // MARK: - (3) Tổ hợp lạ

  private static let onsets = [
    "ngh", "ng", "nh", "ch", "gh", "gi", "kh", "ph", "qu", "th", "tr",
    "b", "c", "d", "đ", "g", "h", "k", "l", "m", "n", "p", "r", "s", "t", "v", "x",
  ]
  private static let toneLabels = ["ngang", "sắc", "huyền", "hỏi", "ngã", "nặng"]
  private static let toneScalarByIndex: [UInt32: Int] = [0x0301: 1, 0x0300: 2, 0x0309: 3, 0x0303: 4, 0x0323: 5]

  /// (chữ không thanh NFC, thanh 0…5) của một chữ thường.
  private static func splitTone(_ word: String) -> (String, Int) {
    var tone = 0
    var scalars = String.UnicodeScalarView()
    for u in word.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars {
      if let t = toneScalarByIndex[u.value] { tone = t } else { scalars.append(u) }
    }
    return (String(scalars).precomposedStringWithCanonicalMapping, tone)
  }

  /// (phụ âm đầu, vần) của chữ không thanh. `gi`/`qu` chỉ là phụ âm đầu khi sau còn nguyên âm.
  private static func splitOnset(_ toneless: String) -> (String, String) {
    func hasVowel(_ s: Substring) -> Bool {
      s.decomposedStringWithCanonicalMapping.contains { "aeiouy".contains($0) }
    }
    for o in onsets where toneless.hasPrefix(o) {
      let rest = toneless.dropFirst(o.count)
      if (o == "gi" || o == "qu"), !hasVowel(rest) { continue }
      return (o, String(rest))
    }
    return ("", toneless)
  }

  private func measureUnknownCombinations(_ syllables: [String]) -> [String] {
    let lexicon = LexiconManager.shared
    var realTriples = Set<String>()
    var onsetRime = Set<String>()
    var rimeTone = Set<String>()
    var onsetSet = Set<String>()
    var rimeSet = Set<String>()
    for s in syllables {
      let (toneless, tone) = Self.splitTone(s)
      let (o, r) = Self.splitOnset(toneless)
      guard !r.isEmpty else { continue }
      onsetSet.insert(o)
      rimeSet.insert(r)
      realTriples.insert("\(o)|\(r)|\(tone)")
      onsetRime.insert("\(o)|\(r)")
      rimeTone.insert("\(r)|\(tone)")
    }

    let p = InputProcessor(method: .Telex)
    var generated = 0
    var rejected = 0
    var mistyped = 0
    var realAnyway = 0
    var tallies: [String: Tally] = [:]
    var byTone: [String: Int] = [:]
    // Phụ âm đầu rỗng xếp cuối để ví dụ đầu mỗi lớp là chữ có phụ âm đầu (dễ đọc hơn).
    for o in onsetSet.sorted(by: { ($0.isEmpty ? 1 : 0, $0) < ($1.isEmpty ? 1 : 0, $1) }) {
      for r in rimeSet.sorted() {
        for tone in 0..<6 where !realTriples.contains("\(o)|\(r)|\(tone)") {
          generated += 1
          let toneless = o + r
          var keys = SyllableKeyEncoder.keys(for: toneless, variant: .telexStandard)
          if tone > 0 { keys.append(Array("sfrxj")[tone - 1]) }
          let typed = type(keys, p)
          if p.stopProcessing || p.wordState.needsRecovery(options: .currentFromDefaults) {
            rejected += 1
            continue
          }
          let (typedToneless, typedTone) = Self.splitTone(typed)
          guard typedToneless == toneless, typedTone == tone,
                VietnameseText.hasDiacritic(typed)
          else {
            mistyped += 1
            continue
          }
          if lexicon.isRealSyllable(typed) {
            realAnyway += 1
            continue
          }
          let cls: String
          if onsetRime.contains("\(o)|\(r)") {
            cls = "đổi thanh (đầu+vần có thật, thanh này không)"
          } else if rimeTone.contains("\(r)|\(tone)") {
            cls = "đổi phụ âm đầu (vần+thanh có thật, với đầu khác)"
          } else {
            cls = "đổi cả đầu lẫn thanh"
          }
          tallies[cls, default: Tally()].add(ok: false, example: "\(keys) → \(typed)")
          byTone["\(cls) × \(Self.toneLabels[tone])", default: 0] += 1
        }
      }
    }

    let unknown = tallies.values.reduce(0) { $0 + $1.total }
    var out = [
      "Từ tập: \(onsetSet.count) phụ âm đầu (kể cả rỗng) × \(rimeSet.count) vần × 6 thanh; bỏ \(realTriples.count) tổ hợp vốn có.",
      "Sinh: \(generated) | validator trả thô (recovery): \(rejected) | gõ ra chữ khác: \(mistyped)"
        + " | vẫn là âm tiết thật (khoá chuẩn/từ điển gói): \(realAnyway) | TỪ LẠ: \(unknown)",
    ]
    for key in tallies.keys.sorted() {
      let t = tallies[key]!
      out.append("- \(key): \(t.total)")
      for e in t.examples { out.append("    ví dụ: \(e)") }
    }
    out.append("Theo lớp × thanh:")
    for key in byTone.keys.sorted() { out.append("  - \(key): \(byTone[key]!)") }
    return out
  }

  // MARK: - Test

  func testMeasureSyllableTyping() throws {
    let syllables = EmbeddedLexiconData.vietnameseWords.sorted()
    var report: [String] = []
    func emit(_ s: String = "") {
      print(s)
      report.append(s)
    }

    emit("# vkey bộ đo âm tiết — \(syllables.count) âm tiết; kiểu dấu mới; tuỳ chọn mặc định")
    let methods: [(String, TypingMethods, Bool)] = [("Telex", .Telex, true), ("VNI", .VNI, false)]

    // (1) thứ tự phím chuẩn
    emit("\n## (1) Gõ đúng theo thứ tự phím chuẩn")
    var standardOK = 0
    var standardTotal = 0
    for (name, method, telex) in methods {
      let p = InputProcessor(method: method)
      var ok = 0
      var bad: [String] = []
      for s in syllables {
        let keys = SyllableKeyEncoder.keys(for: s, variant: telex ? .telexStandard : .vniStandard)
        let r = type(keys, p)
        if r == s {
          ok += 1
        } else if bad.count < Self.maxExamplesPerClass {
          bad.append("\(keys) → \(r) (cần \(s))")
        }
      }
      standardOK += ok
      standardTotal += syllables.count
      emit("\(name): \(ok)/\(syllables.count) = \(Self.pct(ok, syllables.count))")
      for b in bad { emit("  ví dụ hỏng: \(b)") }
    }
    emit("Tổng: \(standardOK)/\(standardTotal) = \(Self.pct(standardOK, standardTotal))")

    // (2) mọi vị trí phím di chuyển
    emit("\n## (2) Phím thanh / mũ-móc-trăng / đ ở mọi vị trí sau chữ đích (lớp = phím × vị trí)")
    emit("Vị trí tính theo chữ cuối của âm tiết; 'a-i-y-o-u-e' coi là nguyên âm, kể cả u của qu, i của gi.")
    var allOK = 0
    var allTotal = 0
    for (name, method, telex) in methods {
      let p = InputProcessor(method: method)
      var tallies: [String: Tally] = [:]
      for s in syllables {
        for pl in Self.placements(of: s, telex: telex) {
          let r = type(pl.keys, p)
          tallies["\(pl.mover.label) | \(pl.positionClass)", default: Tally()]
            .add(ok: r == s, example: "\(pl.keys) → \(r) (cần \(s))")
        }
      }
      let total = tallies.values.reduce(0) { $0 + $1.total }
      let correct = tallies.values.reduce(0) { $0 + $1.correct }
      allOK += correct
      allTotal += total
      emit("\n### \(name): \(correct)/\(total) = \(Self.pct(correct, total))")
      for key in tallies.keys.sorted() {
        let t = tallies[key]!
        emit("- \(key): \(t.correct)/\(t.total) = \(Self.pct(t.correct, t.total))")
        for e in t.examples { emit("    ví dụ hỏng: \(e)") }
      }
    }
    emit("\nTổng (2): \(allOK)/\(allTotal) = \(Self.pct(allOK, allTotal))")

    // (3) tổ hợp validator cho qua nhưng không phải âm tiết thật
    emit("\n## (3) Phụ âm đầu × vần × thanh: gõ Telex ra đúng chữ có dấu, không recovery, nhưng không phải âm tiết thật")
    for line in measureUnknownCombinations(syllables) { emit(line) }

    // (4) gõ tới ≠ phát lại sau Backspace
    emit("\n## (4) Gõ hết phím rồi ⌫ một lần ≠ gõ lại phím[0..<n-1] từ đầu")
    var replayTotal = 0
    var replayMismatch = 0
    var replayExamples: [String] = []
    for (name, method, telex) in methods {
      let p = InputProcessor(method: method)
      var mismatches = 0
      for s in syllables {
        let keys = SyllableKeyEncoder.keys(for: s, variant: telex ? .telexStandard : .vniStandard)
        _ = type(keys, p)
        _ = p.pop(usesNFC: true)
        let afterBackspace = p.transformed.precomposedStringWithCanonicalMapping
        let replayed = type(String(keys.dropLast()), p)
        replayTotal += 1
        if afterBackspace != replayed {
          mismatches += 1
          if replayExamples.count < Self.maxReplayExamples {
            replayExamples.append("\(name) \(keys): ⌫ → \(afterBackspace) | gõ lại \(String(keys.dropLast())) → \(replayed)")
          }
        }
      }
      replayMismatch += mismatches
      emit("\(name): \(mismatches)/\(syllables.count) lệch")
    }
    emit("Tổng: \(replayMismatch)/\(replayTotal) lệch")
    for e in replayExamples { emit("  \(e)") }

    try report.joined(separator: "\n").appending("\n")
      .write(toFile: Self.outputPath, atomically: true, encoding: .utf8)
    print("[measure] đã ghi \(Self.outputPath)")
  }
}
