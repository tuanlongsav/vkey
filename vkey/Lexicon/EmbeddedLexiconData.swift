//
//  EmbeddedLexiconData.swift
//  vkey
//
//  Vietnamese (7,184 syllables loaded from Resources/syllables.txt),
//  offline English fallback (~10.9k common words loaded from Resources/english-common.txt),
//  hand-curated English conflict list, keep-word, and legacy restore datasets
//  shipped inside the app bundle.
//
//  Attribution (kept here so it travels with the data):
//  - Vietnamese syllables: @hieuthi / common-vietnamese-syllables
//    https://github.com/vietnameselanguage/syllable
//    https://gist.github.com/hieuthi/1f5d80fca871f3642f61f7e3de883f3a
//  - English common words (Resources/english-common.txt): SCOWL (Kevin Atkinson,
//    permissive), Open English WordNet (CC BY 4.0) and wordfreq by Robyn Speer
//    (Apache-2.0 code; CC BY-SA 4.0 data), synced from `lexicon-update.json["english"]`.
//  - 1.5.0 extensions credit Wiktionary / Kaikki.org and wordfreq —
//    see LICENSE-DATA.md, CHANGELOG.md and README.md "Ghi công" section.
//

import Foundation
import VKeyCore

/// Embedded data shipped inside the app bundle.
struct EmbeddedLexiconData {
  static let version = 2

  /// Bộ 7.184 âm tiết tiếng Việt chuẩn (@hieuthi), đọc một lần từ
  /// `Resources/syllables.txt` thay vì nhân đôi trong binary + asset catalog.
  static let vietnameseWords: Set<String> = {
    guard let raw = Bundle.textResource("syllables", withExtension: "txt") else {
      return []
    }
    var words = Set<String>()
    words.reserveCapacity(max(64, raw.utf8.count / 5))
    // Tách theo byte LF (0x0A) để hỗ trợ cả LF lẫn CRLF (`split("\n")` không tách `\r\n` trong Swift).
    for line in raw.utf8.split(separator: 0x0A) {
      let token = String(Substring(line)).normalizedDictionaryToken
      if !token.isEmpty { words.insert(token) }
    }
    return words
  }()

  static let englishWords: Set<String> = Set([
    // 4.13: "list" đã loại — Telex thuần "list" → "lít" (từ VN phổ biến),
    // cùng quy tắc v2.8/v2.9 bên dưới (như docs→dóc). EN "list" gõ "lisst"
    // (double-s) hoặc chuyển mode. "this"→"thí", "sax"→"sã" vẫn ở list nhưng
    // bị guard toneKeyCompletesVietnameseWord (WordBuffer) cho VN thắng.
    "of", "if", "see", "text", "expect", "choose", "business", "address", "email",
    "long", "example", "com", "view", "about", "keep", "deep", "sleep", "risk",
    "desk", "disk", "cursor", "param", "career", "peer", "sax", "toto",
    "nurses", "horses", "house", "metric", "off", "class", "pass", "staff",
    "ass", "aff", "arr", "axx", "ajj",
    "they", "them", "their", "then", "there", "these", "this", "that", "those", "than",
    // v2.2.0: vowel-consonant-vowel English words misfiring Telex mũ rule.
    // Pattern: 'e..e', 'a..a', 'o..o' where the second vowel triggers mũ
    // application even though syllable already closed by final consonant.
    "themes", "scheme", "schemes", "scene", "scenes",
    "phone", "phones", "tone", "tones", "stone", "stones", "throne", "thrones",
    "type", "types", "hype", "ripe", "pipe", "wipe", "wine", "vine", "line", "lines",
    "mine", "fine", "dine", "nine", "prime", "time", "times", "lime", "dime",
    "gate", "late", "mate", "rate", "date", "fate", "hate", "plate", "state",
    "page", "rage", "cage", "wage", "age", "stage", "image",
    "code", "node", "mode", "rode", "make", "take", "lake", "fake", "wake", "stake",
    "size", "rise", "wise", "prize", "price", "nice", "rice", "spice", "mice",
    "more", "store", "core", "score", "shore", "before",
    "side", "ride", "hide", "wide", "guide", "slide",
    "bite", "site", "kite", "white", "write", "quite",
    "vote", "note", "wrote", "remote", "quote",
    "rude", "dude",
    "rope", "hope", "scope", "slope",
    "cake", "bake", "snake", "shake", "brake",
    "save", "wave", "have", "behave", "brave", "gave",
    // E-mid words: 'e' + cons + 'e'
    "here", "where",
    // 'a' + cons + 'a' (rare but possible)
    "data", "java", "lava",
    // v2.3.8: Common tech/brand + "oo"-pattern English words bị Telex áp
    // `oo → ô`. Match đầy đủ vào instantRestore để engine bypass Telex NGAY.
    "google", "youtube", "facebook", "twitter", "instagram", "yahoo",
    "amazon", "outlook", "linkedin", "tools", "tool", "sheet", "sheets",
    "doc", "spreadsheet", "spreadsheets",
    // Common "oo" English words mid-typing dễ trigger Telex mu.
    "good", "goods", "wood", "woods", "look", "looks", "looking",
    "book", "books", "cook", "cooks", "took", "boot", "shoot", "shoots", "root",
    "tooth", "teeth", "smooth", "school", "schools", "food", "foods",
    "mood", "moods", "loop", "scoop", "scoops",
    // Common "ee" English words mid-typing dễ trigger Telex mu.
    "feed", "feeds", "need", "needs", "seed", "seeds", "feet", "meet",
    "week", "weeks", "weekend", "weekends",
    // v2.8/v2.9: đã loại các từ EN mà Telex thuần biến đổi ra MỘT TỪ VIỆT HỢP
    // LỆ & phổ biến — instant-restore không được đè khi đang gõ tiếng Việt.
    "screen", "screens", "green", "greens", "feel",
    "feels", "feeling", "feelings", "wheel", "wheels", "three", "agree",
    "between", "freeze", "free", "trees",
    // v3.11+: từ EN có `ou` — instant-restore khi gõ xong cả từ.
    "source", "sources", "count", "counts", "double", "soup", "sound", "sounds",
    "your", "yours", "you", "young", "youth",
    // GĐ10: viết tắt kỹ thuật gõ thường mà gói từ điển chưa có — `ocr` sau chữ Việt bị đọc là
    // đảo phím của `cor` → "cỏ" (nhật ký gõ thật). Phím thô không biến đổi nên instant-restore
    // không đổi gì; chỉ chặn tự sửa.
    "ocr",
  ])

  /// Từ điển tiếng Anh phổ biến dự phòng khi chạy offline (~10.9k từ, đọc một lần từ
  /// `Resources/english-common.txt`, đồng bộ từ `lexicon-update.json["english"]`), hợp với
  /// danh sách xung đột `englishWords`.
  /// CHỈ dùng làm từ điển commit-time (`LexiconManager.enLexicon`), KHÔNG dùng cho
  /// `isInstantRestoreEnglish` (gõ giữa từ phải giữ danh sách hẹp `englishWords`).
  static let fallbackEnglishWords: Set<String> = {
    guard let raw = Bundle.textResource("english-common", withExtension: "txt") else {
      return englishWords
    }
    var words = Set<String>()
    words.reserveCapacity(max(englishWords.count, raw.utf8.count / 7 + englishWords.count))
    for line in raw.utf8.split(separator: 0x0A) {
      let token = String(Substring(line)).normalizedDictionaryToken
      if !token.isEmpty { words.insert(token) }
    }
    words.formUnion(englishWords)
    return words
  }()

  static let keepVietnameseWords: Set<String> = Set([
    "lisa", "maria", "para", "sara"
  ])

  static let legacyRestorePairs: [String: String] = [
    "ò": "of",
    "ì": "if",
    "sê": "see",
    "tê": "tee",
  ]
}
