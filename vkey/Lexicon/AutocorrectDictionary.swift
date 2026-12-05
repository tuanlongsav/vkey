//
//  AutocorrectDictionary.swift
//  vkey
//
//  Từ điển TỰ SỬA nhúng trong app (dựng bằng `Tools/build_autocorrect_dict.py`):
//  tần suất âm tiết (`Resources/autocorrect-syllables.tsv`, Zipf × 100 theo wordfreq)
//  và từ ghép / thành ngữ 2–4 âm tiết kèm tần suất (`Resources/autocorrect-phrases.txt`,
//  `cụm<TAB>Zipf × 100`; từ undertheseanlp, tần suất đếm từ Wikipedia tiếng Việt qua
//  `Tools/count_phrase_freq.py`, CC BY-SA 4.0). Dòng cũ không có cột tần suất vẫn đọc được.
//  Chỉ phục vụ xếp hạng ứng viên của `TypoCorrector`; tách hẳn khỏi từ điển cá nhân.
//

import Foundation
import VKeyCore

final class AutocorrectDictionary {
  static let shared = AutocorrectDictionary()

  private struct Tables {
    var frequency: [String: Int] = [:]
    /// Khoá = các âm tiết nối bằng dấu cách (2–4 âm tiết); giá trị = Zipf × 100 (> 0).
    var phrases: [String: Int] = [:]
    /// Mọi tiền tố thực sự (1…n−1 âm tiết) của mỗi cụm, nối bằng dấu cách.
    var prefixes: Set<String> = []
  }

  /// Độ dài (âm tiết) của cụm được nhận.
  static let phraseSyllableRange = 2...4
  /// Tần suất gán cho dòng cụm không có cột tần suất (cùng mức sàn của âm tiết).
  static let defaultPhraseFrequency = 100

  /// Bảo vệ `tables` / `loadStarted` (giữ rất ngắn — luồng event tap đọc qua đây).
  private let lock = NSLock()
  /// Tuần tự hoá việc phân tích tệp (chậm), tách khỏi `lock`.
  private let parseLock = NSLock()
  private var tables: Tables?
  private var loadStarted = false
  private let loader: () -> Tables

  /// Nạp từ bundle app (mặc định).
  convenience init() {
    self.init(syllableTSV: Bundle.textResource("autocorrect-syllables", withExtension: "tsv") ?? "",
              phraseText: Bundle.textResource("autocorrect-phrases", withExtension: "txt") ?? "")
  }

  /// Nạp từ nội dung tệp cho sẵn (test). Nội dung chỉ được phân tích ở lần tra đầu tiên.
  init(syllableTSV: @escaping @autoclosure () -> String, phraseText: @escaping @autoclosure () -> String) {
    loader = {
      var t = Tables()
      for line in syllableTSV().split(separator: "\n") {
        guard let tab = line.firstIndex(of: "\t"),
              let value = Int(line[line.index(after: tab)...]) else { continue }
        let key = String(line[..<tab]).nfcDictionaryToken
        if !key.isEmpty { t.frequency[key] = value }
      }
      for line in phraseText().split(separator: "\n") {
        var phrasePart = line
        var value = AutocorrectDictionary.defaultPhraseFrequency
        if let tab = line.firstIndex(of: "\t") {
          phrasePart = line[..<tab]
          if let n = Int(line[line.index(after: tab)...].trimmingCharacters(in: .whitespaces)), n > 0 { value = n }
        }
        let words = phrasePart.split(separator: " ").map { String($0).nfcDictionaryToken }.filter { !$0.isEmpty }
        guard AutocorrectDictionary.phraseSyllableRange.contains(words.count) else { continue }
        t.phrases[words.joined(separator: " ")] = value
        for k in 1..<words.count { t.prefixes.insert(words[..<k].joined(separator: " ")) }
      }
      return t
    }
  }

  /// Phân tích hai tệp ngay, đồng bộ (gọi ở nền lúc khởi động; test gọi trước khi tra).
  func warmUp() { _ = loadSynchronously() }

  /// Đã nạp xong chưa.
  var isLoaded: Bool {
    lock.lock()
    defer { lock.unlock() }
    return tables != nil
  }

  /// Tần suất âm tiết (Zipf × 100, ~100…730); `0` khi không có trong từ điển tự sửa.
  func frequency(_ syllable: String) -> Int {
    loaded().frequency[syllable.nfcDictionaryToken] ?? 0
  }

  func containsSyllable(_ syllable: String) -> Bool {
    frequency(syllable) > 0
  }

  /// Tần suất cụm (Zipf × 100, sàn 100) của `words` (2–4 âm tiết, theo thứ tự);
  /// `0` khi không phải cụm trong từ điển (hoặc chưa nạp xong).
  func phraseFrequency(_ words: [String]) -> Int {
    guard Self.phraseSyllableRange.contains(words.count) else { return 0 }
    return loaded().phrases[Self.phraseKey(words)] ?? 0
  }

  /// `words` (2–4 âm tiết, theo thứ tự) là một từ ghép / thành ngữ trong từ điển.
  func containsPhrase(_ words: [String]) -> Bool {
    phraseFrequency(words) > 0
  }

  /// `words` (1…3 âm tiết) là tiền tố THỰC SỰ (ngắn hơn) của ít nhất một cụm trong từ điển.
  func isPhrasePrefix(_ words: [String]) -> Bool {
    guard !words.isEmpty, words.count < Self.phraseSyllableRange.upperBound else { return false }
    return loaded().prefixes.contains(Self.phraseKey(words))
  }

  private static func phraseKey(_ words: [String]) -> String {
    words.map(\.nfcDictionaryToken).joined(separator: " ")
  }

  /// Bảng để tra trên đường gõ phím: KHÔNG BAO GIỜ chờ phân tích tệp. Chưa nạp xong →
  /// khởi động nạp ở nền (một lần) và trả bảng rỗng (bộ sửa coi như không có dữ liệu,
  /// giữ hành vi cũ).
  private func loaded() -> Tables {
    lock.lock()
    if let tables {
      lock.unlock()
      return tables
    }
    let shouldStart = !loadStarted
    loadStarted = true
    lock.unlock()
    if shouldStart {
      DispatchQueue.global(qos: .userInitiated).async { [self] in _ = loadSynchronously() }
    }
    return Tables()
  }

  private func loadSynchronously() -> Tables {
    parseLock.lock()
    defer { parseLock.unlock() }
    lock.lock()
    if let tables {
      lock.unlock()
      return tables
    }
    loadStarted = true
    lock.unlock()
    let t = loader()
    lock.lock()
    tables = t
    lock.unlock()
    return t
  }
}
