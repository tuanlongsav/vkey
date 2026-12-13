//
//  KeySpaceCorrector.swift
//  vkey
//
//  Sửa lỗi gõ nhầm ở không gian PHÍM (không phải không gian chữ): thử mọi biến thể
//  một bước của chuỗi phím thô — bỏ một phím, gộp chuỗi phím trùng, đảo hai phím kề,
//  sửa phụ âm đầu sai luật chính tả; tầng mở rộng thêm chèn một phím dấu bị quên và thay
//  một chữ bằng phím kề — gõ lại từng biến thể bằng engine thật, giữ những kết quả là âm
//  tiết thật. Thuần Foundation.
//

import Foundation

public enum KeySpaceCorrector {
  /// Loại sửa đã áp lên chuỗi phím. Thứ tự (`cost`) = độ "rẻ" giảm dần: khi hai biến thể
  /// cho cùng một chữ, giữ loại rẻ hơn.
  public enum Edit: Int, Comparable, Sendable {
    /// Bỏ một phím trùng với phím kề nó (`gg` → `g`, `ooo` → `oo`), hoặc trùng phím cách nó
    /// đúng một phím dấu (`cjc` → `cj`, VNI `g6g` → `g6`).
    case dropDuplicate
    /// Bỏ ≥ 2 phím của một chuỗi ≥ 3 phím giống nhau liên tiếp (`ooo` → `o`).
    case collapseRun
    /// Bỏ một phím bất kỳ khác.
    case dropKey
    /// Đảo hai phím kề.
    case swapAdjacent
    /// Phụ âm đầu sai luật chính tả theo nguyên âm theo sau: `k`↔`c`, `g`↔`gh`, `ng`↔`ngh`
    /// (`kais` → "cái", `ngir` → "nghỉ", `gees` → "ghế", `ghaf` → "gà").
    case initialSpelling
    /// (Tầng mở rộng) chèn một phím dấu bị quên (`gioi` + `r` → "giỏi").
    case insertMark
    /// (Tầng mở rộng) thay một chữ bằng phím kề trên bàn QWERTY (`phls` → `phos`).
    case adjacentKey
    /// (Tầng sâu) chèn một chữ cái bị bỏ sót (`nguowf` → `nguowif`).
    case insertKey
    /// (Tầng sâu) lỗi kép: bỏ phím gõ lặp rồi sửa thêm một bước của tầng mở rộng
    /// (`ngguoif` → `nguoif` → `nguowif`).
    case repeatPlus
    /// (Tầng sâu) lỗi kép: bỏ phím gõ lặp rồi chèn một chữ bị bỏ sót (`hhi` → `hi` → `hai`,
    /// `rongg` → `rong` → `trong`).
    case repeatInsert
    /// (Telex) bỏ một phím của cặp đúng hai phím `aa` / `ee` / `oo` / `dd` — tức bỏ dấu mũ hay
    /// nét `đ` (`laaj` "lậ" → `laj` "lạ"). Cặp đó là cách gõ dấu chứ không chắc là gõ lặp, nên
    /// không tất định như `dropDuplicate`: chịu phạt và thua cách sửa khớp cụm (`thành` + `laaj`
    /// → "lập"), nhưng vẫn tự áp được khi không có ngữ cảnh như trước.
    case dropDoubledMark
    /// Bỏ một phím là phím kề QWERTY của PHÍM DẤU ngay trước nó (Telex `s f r x j w` sau nguyên
    /// âm): gõ dấu xong ngón tay trượt chạm thêm phím bên cạnh (`donjk` → `donj` "dọn",
    /// `thowifg` → `thowif` "thời", `luownjhg` → `luownjg` "lượng"). Cùng biến thể với `dropKey`,
    /// chỉ phân loại lại; VNI không có (phím số không có phím chữ kề).
    case dropAdjacentExtra

    /// Độ "rẻ" (nhỏ = rẻ).
    public var cost: Int {
      switch self {
      case .dropDuplicate: return 0
      case .initialSpelling: return 1
      case .collapseRun: return 2
      case .dropDoubledMark: return 3
      case .dropAdjacentExtra: return 4
      case .dropKey: return 5
      case .insertMark: return 6
      case .swapAdjacent: return 7
      case .adjacentKey: return 8
      case .insertKey: return 9
      case .repeatPlus: return 10
      case .repeatInsert: return 11
      }
    }

    public static func < (lhs: Edit, rhs: Edit) -> Bool { lhs.cost < rhs.cost }

    /// Gõ thừa phím trùng (`dropDuplicate`, `collapseRun`).
    public var isRepeatedKey: Bool { self == .collapseRun || self == .dropDuplicate }

    /// Lỗi kép: bỏ phím gõ lặp rồi sửa thêm một bước (`repeatPlus`, `repeatInsert`).
    public var isDoubleFix: Bool { self == .repeatPlus || self == .repeatInsert }

    /// Sửa tất định — được nhận ngay khi chắc chắn: gõ lặp phím, chính tả phụ âm đầu.
    public var isDeterministic: Bool { isRepeatedKey || self == .initialSpelling }

    /// Được tự áp không cần khớp cụm: sửa tất định và bỏ phím đúp dấu mũ.
    public var isSafeWithoutContext: Bool { isDeterministic || self == .dropDoubledMark }

    /// Sửa phỏng đoán MỘT bước (bỏ / đảo / chèn phím, phím dấu, phím kề), không phải lỗi kép
    /// hay sửa an toàn.
    public var isGuessEdit: Bool {
      switch self {
      case .dropKey, .dropAdjacentExtra, .swapAdjacent, .insertMark, .adjacentKey, .insertKey: return true
      default: return false
      }
    }

    /// Sửa phỏng đoán của tầng mở rộng / tầng sâu — chỉ được tự áp khi ứng viên khớp cụm với
    /// các từ vừa gõ trước (`TypoCorrector.ContextMatch` ≥ `.bigram`).
    public var requiresContext: Bool {
      switch self {
      case .insertMark, .adjacentKey, .insertKey, .repeatPlus, .repeatInsert: return true
      default: return false
      }
    }
  }

  /// Chữ cái có thể bị bỏ sót trong một âm tiết (chèn lại ở tầng sâu). Không gồm phím chỉ
  /// mang dấu (`f j w z` Telex) — quên phím dấu là việc của `insertMark`.
  static let insertableLetters: [Character] = Array("abcdeghiklmnopqrstuvxy")

  public struct Variant: Equatable {
    public let keys: [Character]
    public let edit: Edit
  }

  /// Phím dấu thanh / dấu mũ của từng kiểu gõ (chen giữa hai phím lặp vẫn tính là lặp).
  public static func markKeys(for method: TypingMethods) -> Set<Character> {
    method == .VNI ? Set("0123456789") : Set("sfrxjw")
  }

  /// `chars` có phím lặp kiểu `dropDuplicate` (trùng phím kề, hoặc trùng qua đúng một phím
  /// dấu) — điều kiện cần để có sửa "gõ lặp phím". Rẻ, dùng làm tiền kiểm.
  public static func hasRepeatedKey(_ chars: [Character], markKeys: Set<Character>) -> Bool {
    let lowered = chars.map { Character($0.lowercased()) }
    for i in lowered.indices.dropFirst() {
      if lowered[i - 1] == lowered[i] { return true }
      if i > 1, lowered[i - 2] == lowered[i], markKeys.contains(lowered[i - 1]),
         !markKeys.contains(lowered[i]) {
        return true
      }
    }
    return false
  }

  /// Chữ gõ đúp thành dấu (Telex `aa → â`, `ee → ê`, `oo → ô`, `dd → đ`); VNI không có.
  public static func doubledMarkLetters(for method: TypingMethods) -> Set<Character> {
    method == .VNI ? [] : Set("aeod")
  }

  /// Mọi biến thể một bước của `chars`, khử trùng theo chuỗi phím (giữ loại sửa rẻ nhất).
  /// Thứ tự: bỏ phím trái → phải, đảo cặp kề trái → phải, rồi gộp chuỗi phím trùng.
  /// `doubledMarks`: bỏ một phím của cặp ĐÚNG hai chữ này là `dropDoubledMark`, không phải
  /// `dropDuplicate`.
  public static func variants(
    of chars: [Character], markKeys: Set<Character> = [], doubledMarks: Set<Character> = []
  ) -> [Variant] {
    guard chars.count >= 2 else { return [] }
    var ordered: [Variant] = []
    var indexByKeys: [String: Int] = [:]
    func add(_ keys: [Character], _ edit: Edit) {
      guard keys != chars else { return }
      let id = String(keys)
      if let i = indexByKeys[id] {
        if edit < ordered[i].edit { ordered[i] = Variant(keys: keys, edit: edit) }
        return
      }
      indexByKeys[id] = ordered.count
      ordered.append(Variant(keys: keys, edit: edit))
    }

    let lowered = chars.map { Character($0.lowercased()) }
    for i in chars.indices {
      var v = chars
      v.remove(at: i)
      let before = i > 0 && lowered[i - 1] == lowered[i]
      let after = i + 1 < chars.count && lowered[i + 1] == lowered[i]
      let duplicate = before || after
        || (i > 1 && lowered[i - 2] == lowered[i] && markKeys.contains(lowered[i - 1])
            && !markKeys.contains(lowered[i]))
      // Cặp đúng hai phím (không có phím giống thứ ba liền kề) của chữ gõ đúp thành dấu.
      let markPair = doubledMarks.contains(lowered[i]) && (before != after)
        && !(before && i > 1 && lowered[i - 2] == lowered[i])
        && !(after && i + 2 < chars.count && lowered[i + 2] == lowered[i])
      // Phím bỏ đi kề phím dấu THANH ngay trước nó trên bàn QWERTY: gõ trượt ngón
      // (`dropAdjacentExtra`: `donjk`, `luownjhg`). Không tính sau `w` (dấu móc/trăng): `suwqr`
      // là `a` gõ trượt sang `q` ("sửa"), bỏ `q` ra "sử" là sửa sai.
      let slip = !duplicate && !markPair && i > 0 && markKeys.contains(lowered[i - 1])
        && lowered[i - 1] != "w"
        && lowered[..<(i - 1)].contains(where: { "aeiouy".contains($0) })
        && QwertyNeighbors.areAdjacent(lowered[i], lowered[i - 1])
      add(v, markPair ? .dropDoubledMark : (duplicate ? .dropDuplicate : (slip ? .dropAdjacentExtra : .dropKey)))
    }
    for i in 0..<(chars.count - 1) where chars[i] != chars[i + 1] {
      var v = chars
      v.swapAt(i, i + 1)
      add(v, .swapAdjacent)
    }
    var start = 0
    while start < chars.count {
      var end = start + 1
      while end < chars.count, lowered[end] == lowered[start] { end += 1 }
      if end - start >= 3 {
        // Bỏ đúng một phím của chuỗi đã là `dropDuplicate`; ở đây bỏ ≥ 2 phím.
        for keep in Set([end - start - 2, 1]).sorted(by: >) where keep >= 1 {
          var v = Array(chars[..<start])
          v.append(contentsOf: chars[start..<(start + keep)])
          v.append(contentsOf: chars[end...])
          add(v, .collapseRun)
        }
      }
      start = end
    }
    if let fixed = initialSpellingVariant(of: chars) {
      add(fixed, .initialSpelling)
    }
    return ordered
  }

  /// Chuỗi phím với phụ âm đầu sửa theo luật chính tả, hoặc `nil` khi phụ âm đầu đã đúng
  /// luật (hay không thuộc các cặp `k`/`c`, `g`/`gh`, `ng`/`ngh`). Xét chữ cái đầu tiên sau
  /// phụ âm đầu trong phím thô: `e`, `i`, `y` là nguyên âm hàng trước (gồm ê do `ee` / `e6`).
  public static func initialSpellingVariant(of chars: [Character]) -> [Character]? {
    let lowered = chars.map { Character($0.lowercased()) }
    func vowel(at i: Int) -> Character? {
      guard i < lowered.count, "aeiouy".contains(lowered[i]) else { return nil }
      return lowered[i]
    }
    func isFront(_ v: Character) -> Bool { v == "e" || v == "i" || v == "y" }
    func h(matching c: Character) -> Character { c.isUppercase ? "H" : "h" }
    var out = chars
    if lowered.starts(with: ["n", "g", "h"]) {
      guard let v = vowel(at: 3), !isFront(v) else { return nil }
      out.remove(at: 2)
    } else if lowered.starts(with: ["n", "g"]) {
      guard let v = vowel(at: 2), v == "e" || v == "i" else { return nil }
      out.insert(h(matching: chars[1]), at: 2)
    } else if lowered.starts(with: ["g", "h"]) {
      guard let v = vowel(at: 2), !isFront(v) else { return nil }
      out.remove(at: 1)
    } else if lowered.first == "g" {
      // `gi` là phụ âm đầu riêng — chỉ `ge` sai luật.
      guard vowel(at: 1) == "e" else { return nil }
      out.insert(h(matching: chars[0]), at: 1)
    } else if lowered.first == "k" {
      guard let v = vowel(at: 1), !isFront(v) else { return nil }
      out[0] = chars[0].isUppercase ? "C" : "c"
    } else if lowered.first == "c" {
      guard let v = vowel(at: 1), isFront(v) else { return nil }
      out[0] = chars[0].isUppercase ? "K" : "k"
    } else {
      return nil
    }
    return out
  }

  /// Biến thể của tầng mở rộng: chèn một phím dấu (`insertMark`) và thay một chữ bằng phím
  /// kề QWERTY (`adjacentKey`, bỏ khi `includeAdjacentKey == false`). Khử trùng theo chuỗi
  /// phím, không gồm `chars`.
  public static func extendedVariants(
    of chars: [Character], method: TypingMethods, includeAdjacentKey: Bool = true
  ) -> [Variant] {
    guard !chars.isEmpty else { return [] }
    var ordered: [Variant] = []
    var seen: Set<String> = [String(chars)]
    func add(_ keys: [Character], _ edit: Edit) {
      guard seen.insert(String(keys)).inserted else { return }
      ordered.append(Variant(keys: keys, edit: edit))
    }
    let lowered = chars.map { Character($0.lowercased()) }
    let allUpper = chars.allSatisfy { !$0.isLowercase }
    func cased(_ c: Character) -> Character { allUpper ? Character(c.uppercased()) : c }
    func inserting(_ c: Character, at i: Int) -> [Character] {
      var v = chars
      v.insert(c, at: i)
      return v
    }

    if method == .VNI {
      // Phím dấu VNI đặt ở cuối từ đều được engine đưa về đúng chỗ.
      for d in "123456789" { add(inserting(d, at: chars.count), .insertMark) }
      if lowered.first == "d", lowered.count < 2 || lowered[1] != "9" {
        add(inserting("9", at: 1), .insertMark)
      }
    } else {
      for k in "sfrxjw" { add(inserting(cased(k), at: chars.count), .insertMark) }
      for (i, c) in lowered.enumerated() {
        // Dấu mũ quên gõ đúp: `tieng` → `tieeng`.
        if "aeo".contains(c), i + 1 >= lowered.count || lowered[i + 1] != c,
           i == 0 || lowered[i - 1] != c {
          add(inserting(chars[i], at: i + 1), .insertMark)
        }
        // Dấu móc / trăng ngay sau nguyên âm (`nguoi` → `nguowi`).
        if "aou".contains(c), i + 1 < lowered.count, lowered[i + 1] != "w" {
          add(inserting(cased("w"), at: i + 1), .insertMark)
        }
      }
      if lowered.first == "d", lowered.count < 2 || lowered[1] != "d" {
        add(inserting(chars[0], at: 1), .insertMark)
      }
    }

    for i in chars.indices where includeAdjacentKey {
      for n in QwertyNeighbors.neighbors(of: chars[i]) {
        var v = chars
        v[i] = n
        add(v, .adjacentKey)
      }
    }
    return ordered
  }

  /// Biến thể tầng sâu: chèn một chữ cái bị bỏ sót (`insertKey`) và lỗi kép "bỏ phím gõ lặp +
  /// một bước tầng mở rộng" (`repeatPlus`). Khử trùng theo chuỗi phím; không gồm `chars`, biến
  /// thể tầng cơ bản và tầng mở rộng của `chars`.
  public static func deepVariants(
    of chars: [Character], method: TypingMethods, includeAdjacentKey: Bool = true
  ) -> [Variant] {
    guard chars.count >= 2 else { return [] }
    var seen: Set<String> = [String(chars)]
    let marks = markKeys(for: method)
    let classic = variants(of: chars, markKeys: marks, doubledMarks: doubledMarkLetters(for: method))
    for v in classic { seen.insert(String(v.keys)) }
    for v in extendedVariants(of: chars, method: method, includeAdjacentKey: includeAdjacentKey) {
      seen.insert(String(v.keys))
    }
    var ordered: [Variant] = []
    for (i, letter) in chars.count <= maxInsertKeyKeys ? insertions(into: chars) : [] {
      var v = chars
      v.insert(letter, at: i)
      if seen.insert(String(v)).inserted { ordered.append(Variant(keys: v, edit: .insertKey)) }
    }
    for v in repeatPlusVariants(of: classic, method: method, includeAdjacentKey: includeAdjacentKey)
    where seen.insert(String(v.keys)).inserted {
      ordered.append(v)
    }
    return ordered
  }

  /// Các cặp (vị trí, chữ) chèn của `insertKey`, theo vị trí rồi theo `insertableLetters`. Bỏ
  /// chữ trùng chữ kề: đó là gõ đúp (dấu mũ `aa`, `dd`… thuộc `insertMark`), không phải bỏ sót.
  private static func insertions(into chars: [Character]) -> [(Int, Character)] {
    let allUpper = chars.allSatisfy { !$0.isLowercase }
    let lowered = chars.map { Character($0.lowercased()) }
    var out: [(Int, Character)] = []
    out.reserveCapacity((chars.count + 1) * insertableLetters.count)
    for i in 0...chars.count {
      for letter in insertableLetters {
        if i > 0, lowered[i - 1] == letter { continue }
        if i < chars.count, lowered[i] == letter { continue }
        out.append((i, allUpper ? Character(letter.uppercased()) : letter))
      }
    }
    return out
  }

  /// Lỗi kép: mỗi biến thể bỏ phím gõ lặp (`isRepeatedKey`, gồm cả cặp dấu mũ đúp
  /// `dropDoubledMark`) của `classic`, sửa thêm một bước tầng mở rộng (`repeatPlus`), hoặc chèn
  /// một chữ bị bỏ sót khi bản bỏ phím lặp còn ≤ `maxRepeatInsertBaseKeys` phím (`repeatInsert`).
  private static func repeatPlusVariants(
    of classic: [Variant], method: TypingMethods, includeAdjacentKey: Bool
  ) -> [Variant] {
    let bases = classic.filter { $0.edit.isRepeatedKey || $0.edit == .dropDoubledMark }
    let plus = bases.flatMap { base in
      extendedVariants(of: base.keys, method: method, includeAdjacentKey: includeAdjacentKey)
        .map { Variant(keys: $0.keys, edit: .repeatPlus) }
    }
    let insert = bases.filter { $0.keys.count <= maxRepeatInsertBaseKeys }.flatMap { base in
      insertions(into: base.keys).map { pair in
        var v = base.keys
        v.insert(pair.1, at: pair.0)
        return Variant(keys: v, edit: .repeatInsert)
      }
    }
    // Hết `repeatPlus` rồi mới tới `repeatInsert` (đắt hơn): cùng chuỗi phím giữ loại rẻ hơn.
    return plus + insert
  }

  /// Âm tiết dài nhất gõ hết 9 phím (`nghieengx`, `truwowngf`, VNI `nghie6ng4`). Lặp + một lỗi
  /// (`repeatPlus`) giữ hoặc bớt độ dài nên chỉ có ích tới 10 phím thô; chèn chữ (`insertKey`)
  /// thêm một phím nên chỉ tới 8. Dài hơn chỉ tốn thời gian ở phím Space (từ tiếng Anh, mã).
  static let maxDeepTierKeys = 10
  static let maxInsertKeyKeys = 8
  /// Lỗi kép "gõ lặp + sót chữ" (`repeatInsert`) chỉ xét khi bản bỏ phím lặp còn tối đa chừng
  /// này phím (phím thô ≤ 6: `hhi`, `rongg`, `qaan`). Câu thật (đúng / sai): 5 phím 14.933 / 400,
  /// 6 phím 14.932 / 400, 8 phím 14.930 / 402 (cùng trọng số −2,0) — chữ dài hơn ít gặp lỗi này mà
  /// thêm ứng viên làm bớt chắc (GĐ16).
  static let maxRepeatInsertBaseKeys = 5

  /// Cụm hai phụ âm đầu từ hợp lệ của tiếng Việt (`ngh` mở đầu bằng `ng`).
  private static let validInitialPairs: Set<String> = ["ch", "gh", "kh", "ng", "nh", "ph", "th", "tr"]

  /// Phụ âm đầu của phím thô có một chữ gõ lặp liền nhau (`ccas`, `llai`, `khhac`, `trren`,
  /// `ngguoif`): tiếng Việt không có phụ âm đầu đôi, nên đây gần như chắc chắn là gõ lặp phím.
  /// Phụ âm đầu = các chữ cái phụ âm đứng trước nguyên âm đầu tiên (Telex: cả `w`, tức "ư").
  /// Telex `dd` là cách gõ "đ" (và `ddd` là "dd" trơn), không tính; VNI gõ "đ" bằng `d9` nên
  /// `dd` vẫn là gõ lặp.
  public static func hasDoubledInitialConsonant(_ raw: String, method: TypingMethods) -> Bool {
    let lowered = Array(raw.lowercased())
    var onsetEnd = 0
    while onsetEnd < lowered.count, lowered[onsetEnd].isASCII, lowered[onsetEnd].isLetter,
          !"aeiouy".contains(lowered[onsetEnd]), !(method != .VNI && lowered[onsetEnd] == "w") {
      onsetEnd += 1
    }
    // Phải còn nguyên âm sau phụ âm đầu (`mm`, `ntn` không phải chữ gõ lặp).
    guard onsetEnd < lowered.count else { return false }
    for i in 0..<max(onsetEnd - 1, 0) where lowered[i] == lowered[i + 1] {
      if method != .VNI, lowered[i] == "d" { continue }
      return true
    }
    return false
  }

  /// Phím thô có dạng chữ viết tắt khi chat: không có nguyên âm (`mng`, `bnh`, `ntn`) mà cũng
  /// không có phím dấu (`hcj`, `tcs`, VNI `th7c1` là chữ Việt quên nguyên âm), hoặc mở đầu bằng
  /// hai phụ âm không thành phụ âm đầu (`hqua`, `tgian`, `lquan`, `nma`). Telex: phím dấu thanh
  /// chen giữa hai phụ âm là gõ dấu sớm, không phải chữ của âm tiết (`pjhast` → "phát": cặp
  /// đầu là `ph`); phím dấu đứng trước nguyên âm thì vẫn là chữ (`tsao` vẫn là viết tắt).
  static func looksLikeAbbreviation(_ raw: String, method: TypingMethods) -> Bool {
    var letters = Array(raw.lowercased())
    func isVowel(_ c: Character) -> Bool {
      "aeiouy".contains(c) || (method != .VNI && c == "w")
    }
    func isConsonant(_ c: Character) -> Bool { c.isASCII && c.isLetter && !isVowel(c) }
    guard letters.contains(where: isVowel) else {
      let hasMarkKey = method == .VNI
        ? letters.contains(where: \.isNumber)
        : letters.count >= 3 && "sfrxj".contains(letters[letters.count - 1])
      return !hasMarkKey
    }
    if method != .VNI, letters.count >= 3, isConsonant(letters[0]), "sfrxj".contains(letters[1]),
       isConsonant(letters[2]), validInitialPairs.contains(String([letters[0], letters[2]])) {
      letters.remove(at: 1)
    }
    guard letters.count >= 2, isConsonant(letters[0]), isConsonant(letters[1]),
          letters[0] != letters[1]
    else { return false }
    return !validInitialPairs.contains(String(letters[0...1]))
  }

  /// Phụ âm đầu của tiếng Việt viết bằng chữ cái thường (không gồm `đ` = `dd`), dài trước.
  private static let teenCodeInitials = [
    "ngh", "ng", "nh", "ch", "gh", "gi", "kh", "ph", "qu", "th", "tr",
    "b", "c", "d", "g", "h", "k", "l", "m", "n", "p", "q", "r", "s", "t", "v", "x",
  ]
  /// Phím thô dài nhất còn coi là tiếng lóng chat đuôi `k` (`looksLikeTeenCodeK`).
  static let teenCodeKMaxKeys = 5
  /// Số nguyên âm tối đa trước `k` (`looksLikeTeenCodeK`). Teen-code đuôi `k` chỉ có một nguyên
  /// âm (`hok`, `bik`, `luk`); hai nguyên âm (`theok`, `coik`, `laok`) thường là gõ thừa phím
  /// `k` kề `o` / `i` — cho tới hai nguyên âm thì câu thật mất thêm 6 ca đúng (GĐ10).
  static let teenCodeKMaxVowels = 1

  /// Phím thô có dạng tiếng lóng chat đuôi `k` (teen-code): phụ âm đầu hợp lệ (hoặc không có) +
  /// MỘT nguyên âm + `k` cuối — nên không có phím dấu (VNI: không phím số) —, tối đa `teenCodeKMaxKeys` phím — `hok` (không), `thik` (thích), `bik` (biết), `mik`
  /// (mình), `luk` (lúc). Tiếng Việt không có âm cuối `k`, nên chữ gõ ra không có thật và mọi
  /// sửa phỏng đoán đều "thấy" một chữ gần đó (`em` + `hok` → "họ" đổi phím kề `k`→`j`, `anh` +
  /// `thik` → "thi" bỏ phím); người gõ thì không gõ sai. Chỉ sửa tất định (phím lặp, chính tả
  /// phụ âm đầu) còn được tự áp (`CommitPolicy.allowsTeenCodeKFix`). Cái giá: gõ thừa `k` sau
  /// chữ một nguyên âm (`chok` → "cho", `chik` → "chim") cũng không còn được sửa xuôi.
  public static func looksLikeTeenCodeK(_ raw: String, method: TypingMethods) -> Bool {
    let s = raw.lowercased()
    guard s.count >= 3, s.count <= teenCodeKMaxKeys, s.hasSuffix("k"), s.allSatisfy(\.isASCII)
    else { return false }
    let body = s.dropLast()
    let initial = teenCodeInitials.first { body.hasPrefix($0) && body.count > $0.count } ?? ""
    let vowels = body.dropFirst(initial.count)
    return !vowels.isEmpty && vowels.count <= teenCodeKMaxVowels
      && vowels.allSatisfy { "aeiouy".contains($0) }
  }

  /// Sửa `raw` thành `word` bằng `edit` chỉ là đọc nhầm một chữ viết tắt khi chat: chèn chữ vào
  /// phím thô dạng viết tắt (`mng` → "mang", `bnh` → "binh"), hoặc bỏ PHÍM ĐẦU của nó (`hqua`
  /// → "qua", `tgian` → "gian": phím đầu là chữ đầu của từ trước). Gõ thừa phím kề thì phím
  /// thừa đi sau phím định gõ (`tgrowj` → "trợ", `hgai` → "hai"), nên vẫn được sửa.
  public static func isAbbreviationMisread(raw: String, word: String, edit: Edit, method: TypingMethods) -> Bool {
    guard edit == .insertKey || edit == .dropKey || edit == .dropAdjacentExtra,
          looksLikeAbbreviation(raw, method: method)
    else { return false }
    if edit == .insertKey { return true }
    guard let first = raw.lowercased().first else { return false }
    return word.vietnameseFolded.first != first
  }

  /// Chữ (NFC) gõ ra từ biến thể tầng sâu của `keys` (như `deepVariants`, trừ `repeatInsert` đổi
  /// vai một phím đã có — xem bộ lọc chữ chèn trong thân hàm), bỏ chữ rỗng, chữ
  /// gốc `original` và chữ đã có trong `excluding`. Gõ theo tiền tố (`PrefixTyper`: phần phím
  /// chung với phím thô / bản bỏ phím lặp chỉ gõ một lần), và bỏ ngay biến thể khi engine dừng
  /// xử lý (`PrefixTyper.liveBuffer`): phần còn lại chỉ nối phím thô, không thành âm tiết. Vì
  /// thế danh sách chỉ thiếu chữ không phải âm tiết so với gõ lại từng biến thể từ đầu. Phím thô dài hơn `maxDeepTierKeys` thì không có biến thể nào, dài hơn
  /// `maxInsertKeyKeys` thì không chèn chữ.
  static func typedDeepVariants(
    keys: String,
    method: TypingMethods,
    env: TypingEnvironment,
    includeAdjacentKey: Bool,
    original: String,
    excluding: Set<String>,
    typer: PrefixTyper? = nil
  ) -> [(word: String, edit: Edit)] {
    let chars = Array(keys)
    guard chars.count >= 2, chars.count <= maxDeepTierKeys else { return [] }
    let typer = typer ?? PrefixTyper(chars, method: method, env: env)
    assert(typer.base == chars)
    let classic = variants(
      of: chars, markKeys: markKeys(for: method), doubledMarks: doubledMarkLetters(for: method))
    var seenKeys: Set<String> = [keys]
    for v in classic { seenKeys.insert(String(v.keys)) }
    for v in extendedVariants(of: chars, method: method, includeAdjacentKey: includeAdjacentKey) {
      seenKeys.insert(String(v.keys))
    }
    var seenWords = excluding
    var out: [(word: String, edit: Edit)] = []
    func emit(_ buffer: WordBuffer, _ edit: Edit) {
      let word = PrefixTyper.nfc(buffer.transformed)
      guard !word.isEmpty, word != original, seenWords.insert(word).inserted else { return }
      out.append((word, edit))
    }

    for (i, letter) in chars.count <= maxInsertKeyKeys ? insertions(into: chars) : [] {
      var v = chars
      v.insert(letter, at: i)
      guard seenKeys.insert(String(v)).inserted, let b = typer.liveBuffer(v) else { continue }
      emit(b, .insertKey)
    }

    // Lỗi kép: biến thể tầng mở rộng của từng bản bỏ phím lặp, gõ theo tiền tố của bản đó
    // (cùng thứ tự `repeatPlusVariants`). Hết `repeatPlus` của mọi bản rồi mới tới `repeatInsert`
    // (đắt hơn): cùng một chữ giữ loại sửa rẻ hơn.
    let bases = classic.filter { $0.edit.isRepeatedKey || $0.edit == .dropDoubledMark }
    var baseTypers: [PrefixTyper?] = Array(repeating: nil, count: bases.count)
    for (n, base) in bases.enumerated() {
      for v in extendedVariants(of: base.keys, method: method, includeAdjacentKey: includeAdjacentKey)
      where seenKeys.insert(String(v.keys)).inserted {
        if baseTypers[n] == nil { baseTypers[n] = PrefixTyper(base.keys, engine: typer.engine, env: env) }
        if let b = baseTypers[n]!.liveBuffer(v.keys) { emit(b, .repeatPlus) }
      }
    }
    for (n, base) in bases.enumerated() where base.keys.count <= maxRepeatInsertBaseKeys {
      var baseLetters: [Character]?
      for (i, letter) in insertions(into: base.keys) {
        var v = base.keys
        v.insert(letter, at: i)
        guard seenKeys.insert(String(v)).inserted else { continue }
        if baseTypers[n] == nil { baseTypers[n] = PrefixTyper(base.keys, engine: typer.engine, env: env) }
        guard let b = baseTypers[n]!.liveBuffer(v) else { continue }
        // Chữ chèn phải là chữ THÊM vào: chữ cái (bỏ dấu) của bản bỏ phím lặp còn nguyên, theo thứ
        // tự, trong chữ gõ ra (`hi` → "hai", `rong` → "trong"). Chèn làm một phím đã có đổi vai
        // thì bỏ (`sse` → `se` + `b` = `bse` "bé": `s` thành dấu sắc) (GĐ16).
        if baseLetters == nil { baseLetters = Array(baseTypers[n]!.original.vietnameseFolded) }
        guard isSubsequence(baseLetters!, of: Array(PrefixTyper.nfc(b.transformed).vietnameseFolded))
        else { continue }
        emit(b, .repeatInsert)
      }
    }
    return out
  }

  /// `a` là dãy con (giữ thứ tự, không cần liền) của `b`.
  static func isSubsequence(_ a: [Character], of b: [Character]) -> Bool {
    var i = 0
    for c in b where i < a.count && c == a[i] { i += 1 }
    return i == a.count
  }

  /// Các âm tiết thật (`isReal`) thu được khi gõ lại biến thể một bước phím của `keys`.
  /// Thứ tự như `variants(of:)`; khử trùng (theo chuỗi NFC), không gồm kết quả của chính
  /// `keys`, tối đa `limit` phần tử.
  public static func candidates(
    keys: String,
    method: TypingMethods,
    env: TypingEnvironment,
    isReal: (String) -> Bool,
    limit: Int = 3
  ) -> [String] {
    guard limit > 0 else { return [] }
    var result: [String] = []
    for (word, _) in typedVariants(keys: keys, method: method, env: env) where isReal(word) {
      result.append(word)
      if result.count >= limit { break }
    }
    return result
  }

  /// Chữ (NFC) gõ ra từ mỗi biến thể của `keys`, kèm loại sửa rẻ nhất cho ra chữ đó.
  /// Bỏ chữ rỗng và chữ trùng kết quả của chính `keys`; giữ thứ tự `variants(of:)`, rồi
  /// (khi `extended`) `extendedVariants(of:method:)`.
  public static func typedVariants(
    keys: String,
    method: TypingMethods,
    env: TypingEnvironment,
    extended: Bool = false,
    includeAdjacentKey: Bool = true,
    reusingBasic basic: [(word: String, edit: Edit)]? = nil
  ) -> [(word: String, edit: Edit)] {
    if !extended, let basic { return basic }
    return typedVariantsWithOriginal(
      keys: keys, method: method, env: env, extended: extended,
      includeAdjacentKey: includeAdjacentKey, reusingBasic: basic
    ).variants
  }

  /// Như `typedVariants`, đồng thời trả luôn chữ gốc gõ từ `keys` (NFC) để `TypoCorrector`
  /// và `CommitPolicy` không phải gõ lại `keys` nhiều lần.
  static func typedVariantsWithOriginal(
    keys: String,
    method: TypingMethods,
    env: TypingEnvironment,
    extended: Bool = false,
    includeAdjacentKey: Bool = true,
    reusingBasic basic: [(word: String, edit: Edit)]? = nil,
    knownOriginal: String? = nil,
    typer: PrefixTyper? = nil
  ) -> (variants: [(word: String, edit: Edit)], original: String) {
    let chars = Array(keys)
    assert(typer == nil || typer!.base == chars)
    if chars.count < 2 || (!extended && basic != nil) {
      let original = knownOriginal ?? typer?.original ?? typed(chars, method: method, env: env)
      return (chars.count >= 2 ? basic ?? [] : [], original)
    }
    // Engine không giữ trạng thái giữa các lần gõ (trạng thái nằm trong `WordBuffer`), và mọi
    // biến thể một bước chung tiền tố với `keys`: gõ theo tiền tố (`PrefixTyper`).
    let typer = typer ?? PrefixTyper(chars, method: method, env: env)
    let original = knownOriginal ?? typer.original

    var indexByWord: [String: Int] = [:]
    var out: [(word: String, edit: Edit)] = []
    let classic = variants(
      of: chars, markKeys: markKeys(for: method), doubledMarks: doubledMarkLetters(for: method))
    var all: [Variant] = classic
    if extended {
      var classicKeys = Set<String>()
      classicKeys.reserveCapacity(classic.count)
      for item in classic { classicKeys.insert(String(item.keys)) }
      let extra = extendedVariants(of: chars, method: method, includeAdjacentKey: includeAdjacentKey)
        .filter { !classicKeys.contains(String($0.keys)) }
      if let basic {
        // Kết quả tầng cơ bản đã gõ sẵn (cùng `keys`): chỉ gõ thêm biến thể mở rộng.
        out = basic
        indexByWord.reserveCapacity(basic.count + extra.count)
        for (i, item) in basic.enumerated() { indexByWord[item.word] = i }
        all = extra
      } else {
        all += extra
        indexByWord.reserveCapacity(all.count)
      }
    } else {
      indexByWord.reserveCapacity(all.count)
    }
    for v in all {
      let word = typer.typed(v.keys)
      guard !word.isEmpty, word != original else { continue }
      if let i = indexByWord[word] {
        if v.edit < out[i].edit { out[i].edit = v.edit }
        continue
      }
      indexByWord[word] = out.count
      out.append((word, v.edit))
    }
    return (out, original)
  }

  /// Gõ nhiều biến thể một bước của cùng chuỗi phím `base`: giữ sẵn trạng thái `WordBuffer`
  /// sau mỗi tiền tố của `base`, nên một biến thể chỉ gõ phần sau đoạn chung với `base` (chèn
  /// phím dấu cuối từ chỉ gõ một phím). `WordBuffer` là kiểu giá trị, engine không giữ trạng
  /// thái, và `newWord()` xoá mọi trạng thái của từ: kết quả trùng với gõ lại từ đầu.
  struct PrefixTyper {
    let base: [Character]
    let engine: TypingMethod
    let env: TypingEnvironment
    /// `states[k]`: `WordBuffer` sau khi gõ `base[0..<k]`.
    let states: [WordBuffer]

    init(_ base: [Character], method: TypingMethods, env: TypingEnvironment) {
      self.init(base, engine: method.makeEngine(), env: env)
    }

    init(_ base: [Character], engine: TypingMethod, env: TypingEnvironment) {
      self.base = base
      self.engine = engine
      self.env = env
      var buffer = WordBuffer()
      buffer.newWord()
      var states = [buffer]
      states.reserveCapacity(base.count + 1)
      for c in base {
        buffer.push(char: c, engine: engine, env: env)
        states.append(buffer)
      }
      self.states = states
    }

    /// Chữ (NFC) gõ ra từ `base`.
    var original: String { Self.nfc(states[base.count].transformed) }

    /// `WordBuffer` sau khi gõ `keys`.
    func buffer(_ keys: [Character]) -> WordBuffer {
      let limit = min(base.count, keys.count)
      var k = 0
      while k < limit, base[k] == keys[k] { k += 1 }
      var b = states[k]
      for c in keys[k...] { b.push(char: c, engine: engine, env: env) }
      return b
    }

    /// Chữ (NFC) gõ ra từ `keys`.
    func typed(_ keys: [Character]) -> String { Self.nfc(buffer(keys).transformed) }

    /// Như `buffer(_:)`, nhưng bỏ dở (`nil`) ngay khi engine dừng xử lý mà không phải vì từ
    /// tiếng Anh (cụm phụ âm bất khả, vần không thể thành âm tiết, huỷ dấu): từ đó trở đi
    /// `WordBuffer` chỉ nối phím thô, giữ nguyên đoạn sai, nên chữ gõ ra không thể là âm tiết.
    /// Dùng cho tầng sâu, nơi phần lớn biến thể (chèn chữ ở đầu từ…) hỏng ngay vài phím sau.
    func liveBuffer(_ keys: [Character]) -> WordBuffer? {
      let limit = min(base.count, keys.count)
      var k = 0
      while k < limit, base[k] == keys[k] { k += 1 }
      var b = states[k]
      if b.stopProcessing, !b.stoppedByEnglishWord { return nil }
      for c in keys[k...] {
        b.push(char: c, engine: engine, env: env)
        if b.stopProcessing, !b.stoppedByEnglishWord { return nil }
      }
      return b
    }

    static func nfc(_ t: String) -> String {
      t.utf8.allSatisfy({ $0 < 0x80 }) ? t : t.precomposedStringWithCanonicalMapping
    }
  }

  /// Gõ `keys` vào một `WordBuffer` mới, trả `transformed` (NFC).
  public static func typed(_ keys: [Character], method: TypingMethods, env: TypingEnvironment) -> String {
    var buffer = WordBuffer()
    return typed(keys, engine: method.makeEngine(), env: env, buffer: &buffer)
  }

  static func typed(_ keys: [Character], engine: TypingMethod, env: TypingEnvironment) -> String {
    var buffer = WordBuffer()
    return typed(keys, engine: engine, env: env, buffer: &buffer)
  }

  static func typed(
    _ keys: [Character], engine: TypingMethod, env: TypingEnvironment, buffer: inout WordBuffer
  ) -> String {
    buffer.newWord()
    for c in keys { buffer.push(char: c, engine: engine, env: env) }
    let t = buffer.transformed
    if t.utf8.allSatisfy({ $0 < 0x80 }) { return t }
    return t.precomposedStringWithCanonicalMapping
  }
}
