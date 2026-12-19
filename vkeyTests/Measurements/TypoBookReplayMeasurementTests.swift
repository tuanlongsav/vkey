import XCTest

@testable import VKeyCore
@testable import vkey

/// Bộ ĐO phát lại SỔ LỖI GÕ thật (`stats/models/typo-book.json`, bản chép NGOÀI repo): mỗi cặp
/// `phím thô → chữ` người dùng đã gặp (vkey tự sửa `applied`, bỏ sót rồi người gõ sửa tay `missed`,
/// hay bị ⌫ hoàn tác `undone`) được gõ lại qua `InputProcessor` thật (Space thật) ở vài ngữ cảnh
/// trái tất định, rồi so chữ trên màn hình với chữ người dùng muốn. Chỉ chạy khi:
///
///     TEST_RUNNER_VKEY_MEASURE=1 \
///     TEST_RUNNER_VKEY_TYPO_BOOK=/a/typo-book.json:/b/typo-book.json \
///     xcodebuild -project vkey.xcodeproj -scheme vkey -destination 'platform=macOS' \
///       -derivedDataPath /tmp/vkey-dd -only-testing:vkeyTests/TypoBookReplayMeasurementTests test
///
/// Nhiều sổ cách nhau `:`; nhãn mỗi sổ = tên thư mục cha của `models/` (vd `may14`, `air`).
/// Báo cáo `vkey-typo-book-replay.txt` + mọi ca `vkey-typo-book-replay-cases.tsv` (thư mục
/// `MeasurementTyping.outputPath`) chứa chữ cá nhân nên chỉ ở `/tmp`, không đưa vào repo / bản tin.
///
/// Sổ KHÔNG lưu ngữ cảnh nên mỗi cặp chạy ở ba ngữ cảnh: đầu câu (không có từ trước), sau "tôi"
/// và sau "là" — đủ để thấy luật nào chỉ chạy khi có ngữ cảnh tiếng Việt. Cặp `applied` có thể chính
/// là tự sửa SAI mà người dùng không hoàn tác (vd thoát dấu `nass` → "ná"); bộ này chỉ báo, không
/// phán — ca phải giữ nguyên đưa vào `typo-phrases.tsv` loại `keep`.
final class TypoBookReplayMeasurementTests: XCTestCase {
  private var snapshot: PinnedDefaults?
  private var books: [(label: String, url: URL)] = []

  private static let contexts: [(name: String, keys: [String])] = [
    ("đầu-câu", []),
    ("sau-tôi", ["tooi"]),
    ("sau-là", ["laf"]),
  ]

  override func setUpWithError() throws {
    try super.setUpWithError()
    try MeasurementTyping.requireMeasureEnabled()
    guard let paths = ProcessInfo.processInfo.environment["VKEY_TYPO_BOOK"], !paths.isEmpty else {
      throw XCTSkip("Cần TEST_RUNNER_VKEY_TYPO_BOOK=<typo-book.json>[:<typo-book.json>…]")
    }
    books = paths.split(separator: ":").map { p in
      let url = URL(fileURLWithPath: String(p))
      let parent = url.deletingLastPathComponent()
      let label = parent.lastPathComponent == "models"
        ? parent.deletingLastPathComponent().lastPathComponent : parent.lastPathComponent
      return (label, url)
    }
    snapshot = MeasurementTyping.applyMeasurementDefaults()
  }

  override func tearDown() {
    snapshot?.restore()
    snapshot = nil
    super.tearDown()
  }

  private struct Entry: Decodable {
    let applied: Double?
    let missed: Double?
    let undone: Double?
  }

  private struct Book: Decodable {
    let entries: [String: Entry]
  }

  private enum Verdict: String, CaseIterable {
    case correct = "đúng"
    case missed = "bỏ sót"
    case wrong = "sai"
  }

  func testReplayTypoBooks() throws {
    var lines: [String] = []
    var tsv = ["#sổ\tnhóm\tngữ_cảnh\tphím_thô\tmong\tchữ_thô\tra\tkq"]
    for book in books {
      let decoded = try JSONDecoder().decode(Book.self, from: Data(contentsOf: book.url))
      // Nhóm: undone > missed > applied (một cặp có thể vừa áp vừa bỏ sót).
      var groups: [String: [(raw: String, word: String)]] = [:]
      for (key, e) in decoded.entries.sorted(by: { $0.key < $1.key }) {
        let parts = key.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else { continue }
        let group = (e.undone ?? 0) > 0 ? "undone" : ((e.missed ?? 0) > 0 ? "missed" : "applied")
        groups[group, default: []].append((parts[0].lowercased(), parts[1].precomposedStringWithCanonicalMapping))
      }
      lines.append("== Sổ [\(book.label)] — \(decoded.entries.count) cặp ==")
      lines.append("nhóm      ngữ cảnh   đúng   bỏ sót sai    tổng")
      for group in ["missed", "applied", "undone"] {
        guard let pairs = groups[group], !pairs.isEmpty else { continue }
        for ctx in Self.contexts {
          var counts: [Verdict: Int] = [:]
          for pair in pairs {
            let o = MeasurementTyping.runSingle(method: .Telex, context: ctx.keys, raw: pair.raw)
            let verdict: Verdict =
              o.final == pair.word ? .correct
              : (o.final == o.rawTyped || o.final == pair.raw ? .missed : .wrong)
            counts[verdict, default: 0] += 1
            tsv.append(
              [book.label, group, ctx.name, pair.raw, pair.word, o.rawTyped, o.final, verdict.rawValue]
                .joined(separator: "\t"))
          }
          func cell(_ s: String, _ w: Int) -> String { s.padding(toLength: w, withPad: " ", startingAt: 0) }
          lines.append(
            cell(group, 10) + cell(ctx.name, 11) + cell(String(counts[.correct] ?? 0), 7)
              + cell(String(counts[.missed] ?? 0), 7) + cell(String(counts[.wrong] ?? 0), 7) + String(pairs.count))
        }
      }
      lines.append("")
    }
    let report = lines.joined(separator: "\n") + "\n"
    print("[typo-book-replay]\n" + report)
    try report.write(
      toFile: MeasurementTyping.outputPath("vkey-typo-book-replay.txt"), atomically: true, encoding: .utf8)
    try (tsv.joined(separator: "\n") + "\n").write(
      toFile: MeasurementTyping.outputPath("vkey-typo-book-replay-cases.tsv"), atomically: true, encoding: .utf8)
  }
}
