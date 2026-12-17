//
//  AutocorrectDictionary.swift
//  vkey
//
//  Từ điển TỰ SỬA nhúng trong app (dựng bằng `Tools/build_autocorrect_dict.py` →
//  `Tools/count_phrase_freq.py --update-syllables` → `Tools/mine_collocations.py`):
//  tần suất âm tiết (`Resources/autocorrect-syllables.tsv`, Zipf × 100 theo wordfreq +
//  bổ cứu Wikipedia tiếng Việt lọc bot) và từ ghép / thành ngữ / collocation 2–4 âm tiết
//  kèm tần suất (`Resources/autocorrect-phrases.txt`, `cụm<TAB>Zipf × 100`; tổng hợp từ
//  underthesea, Kaikki Wiktionary vi/en, UD_Vietnamese-VTB và khai phá cụm từ Wikipedia
//  tiếng Việt lọc bot, CC BY-SA 4.0). Dòng cũ không có cột tần suất vẫn đọc được.
//  Chỉ phục vụ xếp hạng ứng viên của `TypoCorrector`; tách hẳn khỏi từ điển cá nhân.
//
//  Bảng cụm nạp từ tệp dựng sẵn `Resources/autocorrect-phrases.bin` (`CompactPhraseTable`,
//  ánh xạ `mmap`, khỏi dựng lúc mở app); thiếu tệp, hỏng, hoặc kích thước `.txt` không khớp
//  tệp đã ghi trong đó → dựng từ `.txt` như cũ. Đổi `autocorrect-phrases.txt` (hay cách chuẩn
//  hoá khoá) thì sinh lại tệp:
//    TEST_RUNNER_VKEY_UPDATE_PHRASE_BIN=1 xcodebuild -project vkey.xcodeproj -scheme vkey \
//      -destination 'platform=macOS' -derivedDataPath /tmp/vkey-dd \
//      -only-testing:vkeyTests/CompactPhraseTableTests/testBundledBinaryMatchesText test
//  Không sinh lại thì test đó hỏng, và `Tools/release_build.sh` dừng (so SHA-256).
//

import Foundation
import os
import VKeyCore
import VKeyPhraseTable

final class AutocorrectDictionary {
  static let shared = AutocorrectDictionary()

  /// Bảng tra bất biến bọc trong lớp tham chiếu để một lần lấy dưới khoá chỉ tăng
  /// 1 refcount (thay vì sao chép 3 cấu trúc CoW) và dùng chung `Tables.empty`.
  private final class Tables: @unchecked Sendable {
    /// Khoá chuẩn không phụ thuộc vị trí dấu thanh (`VietnameseSyllableKey.lookupKey`) → Zipf × 100.
    /// Gộp biến thể dấu cũ/mới (`hòa` ≡ `hoà`, `tụy` ≡ `tuỵ`) lấy tần suất lớn hơn.
    let frequency: [String: Int]
    /// Khoá = các âm tiết chuẩn hoá nối bằng dấu cách (2–4 âm tiết); giá trị = Zipf × 100 (> 0).
    /// Kèm mọi tiền tố thực sự (1…n−1 âm tiết) của mỗi cụm. Bảng gọn thay `[String: Int]` +
    /// `Set<String>` (~6,1 → ~2,5 MB heap, GĐ6).
    let phrases: CompactPhraseTable
    /// Cặp âm tiết liền nhau trên Wikipedia (`Resources/autocorrect-bigrams.bin`).
    let bigrams: BigramTable

    static let empty = Tables(frequency: [:], phrases: .empty, bigrams: .empty)

    init(frequency: [String: Int], phrases: CompactPhraseTable, bigrams: BigramTable) {
      self.frequency = frequency
      self.phrases = phrases
      self.bigrams = bigrams
    }
  }

  private struct LoadState {
    var tables: Tables?
    var loadStarted = false
  }

  /// Độ dài (âm tiết) của cụm được nhận.
  static let phraseSyllableRange = 2...4
  /// Tần suất gán cho dòng cụm không có cột tần suất (cùng mức sàn của âm tiết).
  static let defaultPhraseFrequency = 100

  /// Bảo vệ `tables` / `loadStarted` (giữ rất ngắn — luồng event tap đọc qua đây).
  private let state = OSAllocatedUnfairLock(initialState: LoadState())
  /// Tuần tự hoá việc phân tích tệp (chậm), tách khỏi `state`.
  private let parseLock = NSLock()
  /// Đọc & đặt về `nil` duy nhất dưới `parseLock` sau khi `loadSynchronously()` xong
  /// để giải phóng 4 `@autoclosure` (và mọi dữ liệu nguồn test có thể capture).
  private var loader: (() -> Tables)?

  private static let log = Logger(subsystem: "dev.longht.vkey", category: "autocorrect")

  /// Nạp từ bundle app (mặc định). Bảng cụm lấy từ tệp dựng sẵn; `.txt` chỉ đọc khi tệp đó
  /// không dùng được.
  convenience init() {
    self.init(syllableTSV: Bundle.textResource("autocorrect-syllables", withExtension: "tsv") ?? "",
              phraseText: Bundle.textResource("autocorrect-phrases", withExtension: "txt") ?? "",
              bigramData: Bundle.dataResource("autocorrect-bigrams", withExtension: "bin"),
              prebuiltPhrases: Self.bundledPhraseTable())
  }

  /// Bảng cụm ánh xạ từ `autocorrect-phrases.bin`; `nil` (kèm log) khi phải dựng từ `.txt`.
  static func bundledPhraseTable() -> CompactPhraseTable? {
    guard let bin = Bundle.resourceURL("autocorrect-phrases", withExtension: "bin") else {
      log.error("thiếu autocorrect-phrases.bin, dựng bảng cụm từ .txt")
      return nil
    }
    var sourceBytes: Int?
    if let txt = Bundle.resourceURL("autocorrect-phrases", withExtension: "txt") {
      var st = stat()
      if stat(txt.path, &st) == 0 { sourceBytes = Int(st.st_size) }
    }
    guard let table = CompactPhraseTable(mappingFile: bin, expectedSourceBytes: sourceBytes) else {
      log.error("autocorrect-phrases.bin hỏng hoặc lệch .txt, dựng bảng cụm từ .txt")
      return nil
    }
    return table
  }

  /// Bảng cụm dựng từ nội dung `autocorrect-phrases.txt` (đúng luật của bộ nạp).
  static func phraseTable(fromText text: String) -> CompactPhraseTable {
    var text = text
    var cache: [AutocorrectDictionaryParser.SmallUTF8Key: String] = [:]
    return AutocorrectDictionaryParser.parsePhrases(&text, cache: &cache)
  }

  /// Bảng cụm đang dùng là bảng ánh xạ từ tệp dựng sẵn (test).
  var usesPrebuiltPhraseTable: Bool { loadSynchronously().phrases.isMapped }

  /// Nạp từ nội dung tệp cho sẵn (test). Nội dung chỉ được phân tích ở lần tra đầu tiên.
  init(
    syllableTSV: @escaping @autoclosure () -> String,
    phraseText: @escaping @autoclosure () -> String,
    bigramData: @escaping @autoclosure () -> Data? = nil,
    prebuiltPhrases: @escaping @autoclosure () -> CompactPhraseTable? = nil
  ) {
    loader = {
      let bigrams = bigramData().flatMap { BigramTable(data: $0) } ?? .empty
      var sylRaw = syllableTSV()
      var keyCache: [AutocorrectDictionaryParser.SmallUTF8Key: String] = [:]
      let frequency = AutocorrectDictionaryParser.parseSyllables(&sylRaw, cache: &keyCache)

      let phrases: CompactPhraseTable
      if let prebuilt = prebuiltPhrases() {
        phrases = prebuilt
      } else {
        var phrRaw = phraseText()
        phrases = AutocorrectDictionaryParser.parsePhrases(&phrRaw, cache: &keyCache)
      }
      return Tables(frequency: frequency, phrases: phrases, bigrams: bigrams)
    }
  }

  /// Phân tích hai tệp ngay, đồng bộ (gọi ở nền lúc khởi động; test gọi trước khi tra).
  func warmUp() { _ = loadSynchronously() }

  /// Đã nạp xong chưa.
  var isLoaded: Bool {
    state.withLock { $0.tables != nil }
  }

  /// Tần suất âm tiết (Zipf × 100, ~100…730); `0` khi không có trong từ điển tự sửa.
  /// Không phân biệt kiểu đặt dấu thanh cũ/mới (`hòa` ≡ `hoà`, `tụy` ≡ `tuỵ`).
  func frequency(_ syllable: String) -> Int {
    let key = VietnameseSyllableKey.lookupKey(syllable)
    guard !key.isEmpty else { return 0 }
    return loaded().frequency[key] ?? 0
  }

  func containsSyllable(_ syllable: String) -> Bool {
    frequency(syllable) > 0
  }

  /// Tần suất cụm (Zipf × 100, sàn 100) của `words` (2–4 âm tiết, theo thứ tự);
  /// `0` khi không phải cụm trong từ điển (hoặc chưa nạp xong).
  func phraseFrequency(_ words: [String]) -> Int {
    guard Self.phraseSyllableRange.contains(words.count) else { return 0 }
    let phrases = loaded().phrases
    return VietnameseSyllableKey.withPhraseLookupUTF8(words) { phrases.value(forUTF8: $0) ?? 0 }
  }

  /// `words` (2–4 âm tiết, theo thứ tự) là một từ ghép / thành ngữ trong từ điển.
  func containsPhrase(_ words: [String]) -> Bool {
    phraseFrequency(words) > 0
  }

  /// `words` (1…3 âm tiết) là tiền tố THỰC SỰ (ngắn hơn) của ít nhất một cụm trong từ điển.
  func isPhrasePrefix(_ words: [String]) -> Bool {
    guard !words.isEmpty, words.count < Self.phraseSyllableRange.upperBound else { return false }
    let phrases = loaded().phrases
    return VietnameseSyllableKey.withPhraseLookupUTF8(words) { phrases.containsPrefix(utf8: $0) }
  }

  /// Bảng cặp âm tiết liền nhau trên Wikipedia (`BigramTable`); rỗng khi thiếu / hỏng tệp.
  var bigramTable: BigramTable { loaded().bigrams }

  /// Bảng để tra trên đường gõ phím: KHÔNG BAO GIỜ chờ phân tích tệp. Chưa nạp xong →
  /// khởi động nạp ở nền (một lần) và trả bảng rỗng (bộ sửa coi như không có dữ liệu,
  /// giữ hành vi cũ).
  private func loaded() -> Tables {
    let (existing, shouldStart): (Tables?, Bool) = state.withLock { s in
      if let tables = s.tables {
        return (tables, false)
      }
      let start = !s.loadStarted
      s.loadStarted = true
      return (nil, start)
    }
    if let existing { return existing }
    if shouldStart {
      DispatchQueue.global(qos: .userInitiated).async { [self] in _ = loadSynchronously() }
    }
    return Tables.empty
  }

  private func loadSynchronously() -> Tables {
    parseLock.lock()
    defer { parseLock.unlock() }
    if let existing = state.withLock({ s -> Tables? in
      s.loadStarted = true
      return s.tables
    }) {
      return existing
    }
    let t = loader?() ?? .empty
    loader = nil
    state.withLock { $0.tables = t }
    return t
  }
}
