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
    /// (Telex) bỏ một phím của cặp đúng hai phím `aa` / `ee` / `oo` / `dd` — tức bỏ dấu mũ hay
    /// nét `đ` (`laaj` "lậ" → `laj` "lạ"). Cặp đó là cách gõ dấu chứ không chắc là gõ lặp, nên
    /// không tất định như `dropDuplicate`: chịu phạt và thua cách sửa khớp cụm (`thành` + `laaj`
    /// → "lập"), nhưng vẫn tự áp được khi không có ngữ cảnh như trước.
    case dropDoubledMark

    /// Độ "rẻ" (nhỏ = rẻ).
    public var cost: Int {
      switch self {
      case .dropDuplicate: return 0
      case .initialSpelling: return 1
      case .collapseRun: return 2
      case .dropDoubledMark: return 3
      case .dropKey: return 4
      case .insertMark: return 5
      case .swapAdjacent: return 6
      case .adjacentKey: return 7
      case .insertKey: return 8
      case .repeatPlus: return 9
      }
    }

    public static func < (lhs: Edit, rhs: Edit) -> Bool { lhs.cost < rhs.cost }

    /// Gõ thừa phím trùng (`dropDuplicate`, `collapseRun`).
    public var isRepeatedKey: Bool { self == .collapseRun || self == .dropDuplicate }

    /// Sửa tất định — được nhận ngay khi chắc chắn: gõ lặp phím, chính tả phụ âm đầu.
    public var isDeterministic: Bool { isRepeatedKey || self == .initialSpelling }

    /// Được tự áp không cần khớp cụm: sửa tất định và bỏ phím đúp dấu mũ.
    public var isSafeWithoutContext: Bool { isDeterministic || self == .dropDoubledMark }

    /// Sửa phỏng đoán của tầng mở rộng / tầng sâu — chỉ được tự áp khi ứng viên khớp cụm với
    /// các từ vừa gõ trước (`TypoCorrector.ContextMatch` ≥ `.bigram`).
    public var requiresContext: Bool {
      switch self {
      case .insertMark, .adjacentKey, .insertKey, .repeatPlus: return true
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
      add(v, markPair ? .dropDoubledMark : (duplicate ? .dropDuplicate : .dropKey))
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
    for (i, letter) in insertions(into: chars) {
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
  /// `dropDoubledMark`) của `classic`, sửa thêm một bước tầng mở rộng.
  private static func repeatPlusVariants(
    of classic: [Variant], method: TypingMethods, includeAdjacentKey: Bool
  ) -> [Variant] {
    classic.filter { $0.edit.isRepeatedKey || $0.edit == .dropDoubledMark }.flatMap { base in
      extendedVariants(of: base.keys, method: method, includeAdjacentKey: includeAdjacentKey)
        .map { Variant(keys: $0.keys, edit: .repeatPlus) }
    }
  }

  /// Âm tiết dài nhất gõ hết 9 phím (`nghieengx`, `truwowngf`, VNI `nghie6ng4`); biến thể tầng
  /// sâu chỉ thêm một phím (chèn chữ) hoặc giữ / bớt độ dài (lặp + một lỗi), nên phím thô dài
  /// hơn 10 không thể ra âm tiết mà chỉ tốn thời gian ở phím Space (từ tiếng Anh, mã dài).
  static let maxDeepTierKeys = 10

  /// Chữ (NFC) gõ ra từ biến thể tầng sâu của `keys` (như `deepVariants`), bỏ chữ rỗng, chữ
  /// gốc `original` và chữ đã có trong `excluding`. Chèn chữ gõ phần phím đứng trước chỗ chèn
  /// MỘT lần cho mọi chữ chèn ở đó, và bỏ ngay biến thể mà chữ chèn làm engine dừng xử lý
  /// (cụm phụ âm bất khả, `WordBuffer.stopProcessing`): phần còn lại chỉ nối phím thô, không
  /// thành âm tiết. Phím thô dài hơn `maxDeepTierKeys` thì không có biến thể nào.
  static func typedDeepVariants(
    keys: String,
    method: TypingMethods,
    env: TypingEnvironment,
    includeAdjacentKey: Bool,
    original: String,
    excluding: Set<String>
  ) -> [(word: String, edit: Edit)] {
    let chars = Array(keys)
    guard chars.count >= 2, chars.count <= maxDeepTierKeys else { return [] }
    let engine = method.makeEngine()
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
      let t = buffer.transformed
      let word = t.utf8.allSatisfy({ $0 < 0x80 }) ? t : t.precomposedStringWithCanonicalMapping
      guard !word.isEmpty, word != original, seenWords.insert(word).inserted else { return }
      out.append((word, edit))
    }

    var prefix = WordBuffer()
    prefix.newWord()
    var prefixLength = 0
    for (i, letter) in insertions(into: chars) {
      while prefixLength < i {
        prefix.push(char: chars[prefixLength], engine: engine, env: env)
        prefixLength += 1
      }
      var v = chars
      v.insert(letter, at: i)
      guard seenKeys.insert(String(v)).inserted else { continue }
      var b = prefix
      b.push(char: letter, engine: engine, env: env)
      if b.stopProcessing, !b.stoppedByEnglishWord, !prefix.stopProcessing { continue }
      for c in chars[i...] { b.push(char: c, engine: engine, env: env) }
      emit(b, .insertKey)
    }

    var buffer = WordBuffer()
    for v in repeatPlusVariants(of: classic, method: method, includeAdjacentKey: includeAdjacentKey)
    where seenKeys.insert(String(v.keys)).inserted {
      buffer.newWord()
      for c in v.keys { buffer.push(char: c, engine: engine, env: env) }
      emit(buffer, .repeatPlus)
    }
    return out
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
    knownOriginal: String? = nil
  ) -> (variants: [(word: String, edit: Edit)], original: String) {
    let chars = Array(keys)
    // Engine không giữ trạng thái giữa các lần gõ (trạng thái nằm trong `WordBuffer`):
    // dựng một lần và tái sử dụng một `WordBuffer` cho mọi biến thể.
    let engine = method.makeEngine()
    var buffer = WordBuffer()
    let original = knownOriginal ?? typed(chars, engine: engine, env: env, buffer: &buffer)
    guard chars.count >= 2 else { return ([], original) }
    if !extended, let basic { return (basic, original) }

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
      let word = typed(v.keys, engine: engine, env: env, buffer: &buffer)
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
