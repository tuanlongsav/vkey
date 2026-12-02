import Defaults
import XCTest

@testable import VKeyCore
@testable import vkey

/// Ảnh chụp vàng của hành vi gõ HIỆN TẠI. Các bước refactor engine/Input phải giữ
/// nguyên tệp `Fixtures/typing-golden.tsv`.
///
/// Mỗi dòng TSV: `kiểu gõ <TAB> bộ tuỳ chọn <TAB> phím <TAB> kết quả [<TAB> dãy Backspace]`.
/// - kiểu gõ: `telex` (thanh ở cuối), `telex-after-vowel` (thanh ngay sau cụm nguyên âm),
///   `telex-cap` (chữ đầu viết hoa), `vni`, `en-telex`/`en-vni` (từ tiếng Anh nhúng).
/// - bộ tuỳ chọn: `default`, `old-tone` (`newStyleTonePlacement = false`),
///   `free-mark` (`freeMarkModeEnabled = true`).
/// - dãy Backspace: `transformed` sau mỗi lần `pop`, nối bằng `|`.
/// Dòng bắt đầu bằng `#` là chú thích (có `lexicon=`: từ điển nhúng hay gói cập nhật
/// ở `~/Library/Application Support/vkey/lexicon`; nếu máy chạy khác thì test bị bỏ qua
/// vì so sánh sẽ vô nghĩa — `LexiconManager.shared` đọc gói này, test không đổi được).
///
/// Cập nhật fixture (CHỈ khi cố ý đổi hành vi; host app không sandbox nên ghi thẳng
/// vào đường dẫn nguồn):
///
///     TEST_RUNNER_VKEY_UPDATE_GOLDEN=1 xcodebuild -project vkey.xcodeproj -scheme vkey \
///       -destination 'platform=macOS' -derivedDataPath /tmp/vkey-dd \
///       -only-testing:vkeyTests/TypingGoldenTests test
///
/// (xcodebuild chuyển `TEST_RUNNER_VKEY_UPDATE_GOLDEN` thành `VKEY_UPDATE_GOLDEN` trong tiến trình test.)
final class TypingGoldenTests: XCTestCase {
  private static let fixtureURL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()  // GoldenTests/
    .appendingPathComponent("../Fixtures/typing-golden.tsv")
    .standardizedFileURL

  private static let formatVersion = 1
  private static let maxReportedMismatches = 30

  // MARK: - Defaults sandbox (đặt tường minh, khôi phục ở tearDown)

  private var restore: [() -> Void] = []

  private func pin<T: Defaults.Serializable>(_ key: Defaults.Key<T>, _ value: T) {
    let old = Defaults[key]
    restore.append { Defaults[key] = old }
    Defaults[key] = value
  }

  private func setEngineDefaults(newStyle: Bool, freeMark: Bool) {
    Defaults[.newStyleTonePlacement] = newStyle
    Defaults[.freeMarkModeEnabled] = freeMark
  }

  override func setUp() {
    super.setUp()
    pin(.autoTypoCorrection, true)
    pin(.newStyleTonePlacement, true)
    pin(.freeMarkModeEnabled, false)
    pin(.allowedZWJF, true)
    pin(.spellCheckEnabled, true)
    pin(.englishAutoRestoreEnabled, true)
    pin(.restorePolicy, .vietnameseFirst)
    pin(.useEnVnReference, true)
    pin(.suggestionEnabled, Defaults.Keys.suggestionEnabled.defaultValue)
    pin(.autoApplyHighConfidenceSuggestion, Defaults.Keys.autoApplyHighConfidenceSuggestion.defaultValue)
    pin(.personalDictionaryEnabled, Defaults.Keys.personalDictionaryEnabled.defaultValue)
    pin(.userAllowWords, [])
    pin(.userDenyWords, [])
    pin(.userKeepWords, [])
    // Chính sách "Từ lạ" mặc định: không chặn giữa chừng (fixture dựng trước khi có chính sách).
    pin(.unknownSyllablePolicy, .restoreRaw)
  }

  override func tearDown() {
    for undo in restore.reversed() { undo() }
    restore = []
    super.tearDown()
  }

  // MARK: - Chạy một ca

  private struct OptionSet {
    let name: String
    let newStyle: Bool
    let freeMark: Bool
  }

  private static let optionSets = [
    OptionSet(name: "default", newStyle: true, freeMark: false),
    OptionSet(name: "old-tone", newStyle: false, freeMark: false),
    OptionSet(name: "free-mark", newStyle: true, freeMark: true),
  ]

  private func run(keys: String, method: TypingMethods, backspaces: Bool) -> (typed: String, backspace: String?) {
    let p = InputProcessor(method: method)
    p.newWord()
    for c in keys { p.push(char: c) }
    let typed = p.transformed
    guard backspaces else { return (typed, nil) }
    var seq: [String] = []
    for _ in 0..<keys.count {
      _ = p.pop(usesNFC: true)
      seq.append(p.transformed)
    }
    return (typed, seq.joined(separator: "|"))
  }

  private static func esc(_ s: String) -> String {
    s.replacingOccurrences(of: "\\", with: "\\\\")
      .replacingOccurrences(of: "\t", with: "\\t")
      .replacingOccurrences(of: "\n", with: "\\n")
      .replacingOccurrences(of: "\r", with: "\\r")
  }

  private func line(_ method: String, _ options: String, _ keys: String, _ r: (typed: String, backspace: String?)) -> String {
    var cols = [method, options, Self.esc(keys), Self.esc(r.typed)]
    if let b = r.backspace { cols.append(Self.esc(b)) }
    return cols.joined(separator: "\t")
  }

  // MARK: - Sinh fixture

  private struct Generated {
    var lines: [String]
    var anomalies: [String: [String]]  // kiểu gõ -> "âm tiết → kết quả" (bộ mặc định)
  }

  private func generate() -> Generated {
    let syllables = EmbeddedLexiconData.vietnameseWords.sorted()
    let english = EmbeddedLexiconData.englishWords.sorted()
    var anomalies: [String: [String]] = [:]

    // buckets[optionIndex][syllableIndex] = các dòng của ba kiểu gõ (+ biến thể viết hoa)
    var buckets: [[[String]]] = []
    for opt in Self.optionSets {
      setEngineDefaults(newStyle: opt.newStyle, freeMark: opt.freeMark)
      let isDefault = opt.name == "default"
      var perSyllable: [[String]] = []
      perSyllable.reserveCapacity(syllables.count)
      for s in syllables {
        var out: [String] = []
        let tk = SyllableKeyEncoder.keys(for: s, variant: .telexStandard)
        let ta = SyllableKeyEncoder.keys(for: s, variant: .telexToneAfterVowel)
        let vk = SyllableKeyEncoder.keys(for: s, variant: .vniStandard)
        let rt = run(keys: tk, method: .Telex, backspaces: isDefault)
        let ra = run(keys: ta, method: .Telex, backspaces: false)
        let rv = run(keys: vk, method: .VNI, backspaces: isDefault)
        out.append(line("telex", opt.name, tk, rt))
        out.append(line("telex-after-vowel", opt.name, ta, ra))
        out.append(line("vni", opt.name, vk, rv))
        if isDefault {
          let ck = SyllableKeyEncoder.keys(for: s, variant: .telexStandard, capitalizeFirst: true)
          out.append(line("telex-cap", opt.name, ck, run(keys: ck, method: .Telex, backspaces: false)))
          for (name, r) in [("telex", rt), ("telex-after-vowel", ra), ("vni", rv)]
          where r.typed.precomposedStringWithCanonicalMapping != s {
            anomalies[name, default: []].append("\(s) → \(r.typed)")
          }
        }
        perSyllable.append(out)
      }
      buckets.append(perSyllable)
    }

    var lines = ["# vkey typing golden v\(Self.formatVersion); lexicon=\(Self.lexiconIdentity())"]
    lines.reserveCapacity(syllables.count * 10 + english.count * 2)
    for i in syllables.indices {
      for b in buckets { lines.append(contentsOf: b[i]) }
    }

    setEngineDefaults(newStyle: true, freeMark: false)
    for w in english {
      lines.append(line("en-telex", "default", w, run(keys: w, method: .Telex, backspaces: true)))
      lines.append(line("en-vni", "default", w, run(keys: w, method: .VNI, backspaces: true)))
    }
    return Generated(lines: lines, anomalies: anomalies)
  }

  /// `embedded-vN`, hoặc `package-vN` nếu `LexiconManager.shared` sẽ nạp gói cập nhật mới hơn.
  private static func lexiconIdentity() -> String {
    let url = FileManager.default
      .urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
      .appendingPathComponent("vkey/lexicon/lexicon-update.json")
    if let url, let data = try? Data(contentsOf: url),
      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let v = obj["version"] as? Int, v > EmbeddedLexiconData.version
    {
      return "package-v\(v)"
    }
    return "embedded-v\(EmbeddedLexiconData.version)"
  }

  // MARK: - Test

  func testTypingMatchesGoldenFixture() throws {
    let generated = generate()
    let anomalySummary = generated.anomalies.sorted { $0.key < $1.key }
      .map { "\($0.key): \($0.value.count) âm tiết không ra lại đúng, ví dụ \($0.value.prefix(10).joined(separator: ", "))" }
      .joined(separator: "\n")
    print("[golden] \(generated.lines.count) dòng\n\(anomalySummary)")

    if ProcessInfo.processInfo.environment["VKEY_UPDATE_GOLDEN"] == "1" {
      let text = generated.lines.joined(separator: "\n") + "\n"
      try text.write(to: Self.fixtureURL, atomically: true, encoding: .utf8)
      print("[golden] đã ghi \(Self.fixtureURL.path)")
      return
    }

    let raw = try String(contentsOf: Self.fixtureURL, encoding: .utf8)
    var expected = raw.components(separatedBy: "\n")
    if expected.last == "" { expected.removeLast() }

    if let header = expected.first, header.hasPrefix("# "), generated.lines.first != header {
      throw XCTSkip("Môi trường từ điển khác fixture (fixture: \(header); máy này: \(generated.lines[0])) — so sánh vô nghĩa.")
    }

    var mismatches = 0
    var report: [String] = []
    for i in 0..<max(expected.count, generated.lines.count) {
      let e = i < expected.count ? expected[i] : "<thiếu>"
      let a = i < generated.lines.count ? generated.lines[i] : "<thiếu>"
      if e != a {
        mismatches += 1
        if report.count < Self.maxReportedMismatches {
          report.append("dòng \(i + 1)\n  kỳ vọng: \(e)\n  thực tế: \(a)")
        }
      }
    }
    if mismatches > 0 {
      print(report.joined(separator: "\n"))
      XCTFail("Ảnh chụp vàng lệch \(mismatches)/\(max(expected.count, generated.lines.count)) dòng (in \(report.count) dòng đầu):\n" + report.joined(separator: "\n"))
    }
  }
}
