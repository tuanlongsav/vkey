//
//  AutocorrectDictionary.swift
//  vkey
//
//  Từ điển TỰ SỬA nhúng trong app (dựng bằng `Tools/build_autocorrect_dict.py`):
//  tần suất âm tiết (`Resources/autocorrect-syllables.tsv`, Zipf × 100 theo wordfreq)
//  và từ ghép 2–3 âm tiết (`Resources/autocorrect-phrases.txt`, undertheseanlp).
//  Chỉ phục vụ xếp hạng ứng viên của `TypoCorrector`; tách hẳn khỏi từ điển cá nhân.
//

import Foundation

final class AutocorrectDictionary {
  static let shared = AutocorrectDictionary()

  private struct Tables {
    var frequency: [String: Int] = [:]
    var phrases: Set<String> = []
  }

  private let lock = NSLock()
  private var tables: Tables?
  private let loader: () -> Tables

  /// Nạp từ bundle app (mặc định).
  convenience init() {
    self.init(syllableTSV: Self.bundleText("autocorrect-syllables", "tsv"),
              phraseText: Self.bundleText("autocorrect-phrases", "txt"))
  }

  /// Nạp từ nội dung tệp cho sẵn (test). Nội dung chỉ được phân tích ở lần tra đầu tiên.
  init(syllableTSV: @escaping @autoclosure () -> String, phraseText: @escaping @autoclosure () -> String) {
    loader = {
      var t = Tables()
      for line in syllableTSV().split(separator: "\n") {
        guard let tab = line.firstIndex(of: "\t"),
              let value = Int(line[line.index(after: tab)...]) else { continue }
        let key = Self.normalize(String(line[..<tab]))
        if !key.isEmpty { t.frequency[key] = value }
      }
      for line in phraseText().split(separator: "\n") {
        let key = Self.normalize(String(line))
        if !key.isEmpty { t.phrases.insert(key) }
      }
      return t
    }
  }

  /// Phân tích hai tệp ngay (gọi ở nền lúc khởi động để lần sửa đầu không phải chờ).
  func warmUp() { _ = loaded() }

  /// Tần suất âm tiết (Zipf × 100, ~100…730); `0` khi không có trong từ điển tự sửa.
  func frequency(_ syllable: String) -> Int {
    loaded().frequency[Self.normalize(syllable)] ?? 0
  }

  func containsSyllable(_ syllable: String) -> Bool {
    frequency(syllable) > 0
  }

  /// `words` (2–3 âm tiết, theo thứ tự) là một từ ghép trong từ điển.
  func containsPhrase(_ words: [String]) -> Bool {
    guard words.count >= 2 else { return false }
    return loaded().phrases.contains(words.map(Self.normalize).joined(separator: " "))
  }

  private func loaded() -> Tables {
    lock.lock()
    defer { lock.unlock() }
    if let tables { return tables }
    let t = loader()
    tables = t
    return t
  }

  static func normalize(_ s: String) -> String {
    s.normalizedDictionaryToken.precomposedStringWithCanonicalMapping
  }

  private static func bundleText(_ name: String, _ ext: String) -> String {
    let url = Bundle.main.url(forResource: name, withExtension: ext)
      ?? Bundle.allBundles.compactMap { $0.url(forResource: name, withExtension: ext) }.first
    guard let url, let raw = try? String(contentsOf: url, encoding: .utf8) else { return "" }
    return raw
  }
}
