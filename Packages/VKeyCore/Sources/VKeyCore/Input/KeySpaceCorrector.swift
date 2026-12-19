//
//  KeySpaceCorrector.swift
//  VKeyCore
//
//  Sửa lỗi gõ nhầm ở không gian PHÍM (không phải không gian chữ): thử mọi biến thể
//  một bước của chuỗi phím thô — bỏ một phím, gộp chuỗi phím trùng, đảo hai phím kề,
//  sửa phụ âm đầu sai luật chính tả; tầng mở rộng thêm chèn một phím dấu bị quên và thay
//  một chữ bằng phím kề — gõ lại từng biến thể bằng engine thật, giữ những kết quả là âm
//  tiết thật. Thuần Foundation.
//
//  Phân loại hình dạng phím thô: `KeySpaceCorrector+KeyShapes.swift`.
//  Gõ lại theo tiền tố (`PrefixTyper`) và API gõ biến thể: `KeySpaceCorrector+PrefixTyper.swift`.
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
    /// Bỏ một phím CHỮ (không phải phím dấu) là phím kề QWERTY của phím chữ ngay TRƯỚC nó: ngón
    /// tay chạm cả phím bên cạnh phím định gõ (`thjam` → `tham`, `lkusc` → `lusc` "lúc", `xinm`
    /// → "xin", `coonmg` → "công", `luisc` → "lúc"). Sổ lỗi gõ thật (GĐ22): phím thừa luôn đứng
    /// SAU phím định gõ. Cùng biến thể với `dropKey`, chỉ phân loại lại.
    case dropNeighborExtra

    /// Độ "rẻ" (nhỏ = rẻ).
    public var cost: Int {
      switch self {
      case .dropDuplicate: return 0
      case .initialSpelling: return 1
      case .collapseRun: return 2
      case .dropDoubledMark: return 3
      case .dropAdjacentExtra: return 4
      case .dropNeighborExtra: return 4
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

    /// Sửa một nửa lỗi kép: bỏ phím lặp (`isRepeatedKey`) hoặc bỏ nửa cặp dấu mũ/đ (`dropDoubledMark`).
    public var isHalfFix: Bool { isRepeatedKey || self == .dropDoubledMark }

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
      case .dropKey, .dropAdjacentExtra, .dropNeighborExtra, .swapAdjacent, .insertMark, .adjacentKey, .insertKey:
        return true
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

  /// Phím dấu thanh / dấu mũ của từng kiểu gõ (chen giữa hai phím lặp vẫn tính là lặp).
  public static func markKeys(for method: TypingMethods) -> Set<Character> {
    method == .VNI ? Set("0123456789") : Set("sfrxjw")
  }

  /// Chữ gõ đúp thành dấu (Telex `aa → â`, `ee → ê`, `oo → ô`, `dd → đ`); VNI không có.
  public static func doubledMarkLetters(for method: TypingMethods) -> Set<Character> {
    method == .VNI ? [] : Set("aeod")
  }

  /// Khoá khử trùng biến thể phím không phân biệt hoa/thường (`hasUppercase == false` bỏ qua bước
  /// quét/hạ chữ thường vì mọi biến thể sinh từ phím thường đều đã là chữ thường).
  static func normalizedKeyID(_ keys: [Character], hasUppercase: Bool = true) -> String {
    let raw = String(keys)
    return hasUppercase ? raw.lowercased() : raw
  }

  /// Khoá khử trùng chữ (đã NFC) không phân biệt hoa/thường (`hasUppercase == false` dùng thẳng).
  static func normalizedWordKey(_ nfcWord: String, hasUppercase: Bool = true) -> String {
    hasUppercase ? nfcWord.nfcLowercased : nfcWord
  }

  /// Mọi biến thể một bước của `chars`, khử trùng theo chuỗi phím không phân biệt hoa/thường
  /// (giữ loại sửa rẻ nhất, hoà giữ bản còn chữ hoa đầu).
  /// Thứ tự: bỏ phím trái → phải, đảo cặp kề trái → phải, rồi gộp chuỗi phím trùng.
  /// `doubledMarks`: bỏ một phím của cặp ĐÚNG hai chữ này là `dropDoubledMark`, không phải
  /// `dropDuplicate`.
  public static func variants(
    of chars: [Character], markKeys: Set<Character> = [], doubledMarks: Set<Character> = []
  ) -> [Variant] {
    guard chars.count >= 2 else { return [] }
    let hasUpper = chars.contains(where: \.isUppercase)
    let lowered = hasUpper ? chars.map { Character($0.lowercased()) } : chars
    let originalLower = String(lowered)
    var ordered: [Variant] = []
    var indexByKeys: [String: Int] = [:]
    func add(_ keys: [Character], _ edit: Edit) {
      let id = normalizedKeyID(keys, hasUppercase: hasUpper)
      guard id != originalLower else { return }
      if let i = indexByKeys[id] {
        if edit < ordered[i].edit
            || (hasUpper && edit == ordered[i].edit
                && keys.first?.isUppercase == true
                && ordered[i].keys.first?.isUppercase == false) {
          ordered[i] = Variant(keys: keys, edit: edit)
        }
        return
      }
      indexByKeys[id] = ordered.count
      ordered.append(Variant(keys: keys, edit: edit))
    }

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
      // Phím thừa kề phím chữ ngay trước nó (`dropNeighborExtra`, GĐ22): `xinm`, `lkusc`. Phím
      // dấu chỉ tính khi chưa có nguyên âm nào trước nó — chưa có gì để đặt dấu (`thjam`).
      let neighborSlip = !duplicate && !markPair && !slip && i > 0
        && (!markKeys.contains(lowered[i])
          || !lowered[..<i].contains(where: { "aeiouy".contains($0) }))
        && !markKeys.contains(lowered[i - 1])
        && QwertyNeighbors.areAdjacent(lowered[i], lowered[i - 1])
      add(
        v,
        markPair
          ? .dropDoubledMark
          : (duplicate
            ? .dropDuplicate
            : (slip ? .dropAdjacentExtra : (neighborSlip ? .dropNeighborExtra : .dropKey))))
    }
    for i in 0..<(chars.count - 1) where lowered[i] != lowered[i + 1] {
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
    let hasUpper = chars.contains(where: \.isUppercase)
    let lowered = hasUpper ? chars.map { Character($0.lowercased()) } : chars
    var ordered: [Variant] = []
    var seen: Set<String> = [String(lowered)]
    func add(_ keys: [Character], _ edit: Edit) {
      guard seen.insert(normalizedKeyID(keys, hasUppercase: hasUpper)).inserted else { return }
      ordered.append(Variant(keys: keys, edit: edit))
    }
    let allUpper = hasUpper && chars.allSatisfy { !$0.isLowercase }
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
    let hasUpper = chars.contains(where: \.isUppercase)
    var seen: Set<String> = [normalizedKeyID(chars, hasUppercase: hasUpper)]
    let marks = markKeys(for: method)
    let classic = variants(of: chars, markKeys: marks, doubledMarks: doubledMarkLetters(for: method))
    for v in classic { seen.insert(normalizedKeyID(v.keys, hasUppercase: hasUpper)) }
    for v in extendedVariants(of: chars, method: method, includeAdjacentKey: includeAdjacentKey) {
      seen.insert(normalizedKeyID(v.keys, hasUppercase: hasUpper))
    }
    var ordered: [Variant] = []
    for (i, letter) in chars.count <= maxInsertKeyKeys ? insertions(into: chars) : [] {
      var v = chars
      v.insert(letter, at: i)
      if seen.insert(normalizedKeyID(v, hasUppercase: hasUpper)).inserted {
        ordered.append(Variant(keys: v, edit: .insertKey))
      }
    }
    for v in repeatPlusVariants(of: classic, method: method, includeAdjacentKey: includeAdjacentKey)
    where seen.insert(normalizedKeyID(v.keys, hasUppercase: hasUpper)).inserted {
      ordered.append(v)
    }
    return ordered
  }

  /// Các cặp (vị trí, chữ) chèn của `insertKey`, theo vị trí rồi theo `insertableLetters`. Bỏ
  /// chữ trùng chữ kề: đó là gõ đúp (dấu mũ `aa`, `dd`… thuộc `insertMark`), không phải bỏ sót.
  static func insertions(into chars: [Character]) -> [(Int, Character)] {
    let hasUpper = chars.contains(where: \.isUppercase)
    let allUpper = hasUpper && chars.allSatisfy { !$0.isLowercase }
    let lowered = hasUpper ? chars.map { Character($0.lowercased()) } : chars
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

  /// Lỗi kép: mỗi biến thể bỏ phím gõ lặp (`isHalfFix`) của `classic`, sửa thêm một bước tầng
  /// mở rộng (`repeatPlus`), hoặc chèn một chữ bị bỏ sót khi bản bỏ phím lặp còn ≤
  /// `maxRepeatInsertBaseKeys` phím (`repeatInsert`).
  private static func repeatPlusVariants(
    of classic: [Variant], method: TypingMethods, includeAdjacentKey: Bool
  ) -> [Variant] {
    let bases = classic.filter { $0.edit.isHalfFix }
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
}
