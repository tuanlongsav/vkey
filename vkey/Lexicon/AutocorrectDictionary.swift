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

  /// Bảo vệ `tables` / `loadStarted` (giữ rất ngắn — luồng event tap đọc qua đây).
  private let lock = NSLock()
  /// Tuần tự hoá việc phân tích tệp (chậm), tách khỏi `lock`.
  private let parseLock = NSLock()
  private var tables: Tables?
  private var loadStarted = false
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
