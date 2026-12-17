//
//  KeySpaceCorrector+PrefixTyper.swift
//  VKeyCore
//
//  Gõ lại biến thể theo tiền tố (`PrefixTyper`), đệm danh sách biến thể dùng chung giữa
//  3 tầng (`VariantCache`), và các hàm gõ biến thể tầng cơ bản / mở rộng / sâu.
//

import Foundation

extension KeySpaceCorrector {
  /// Đệm danh sách biến thể phím (`variants` và `extendedVariants`) cho MỘT lần đánh giá 3 tầng
  /// trên cùng `(chars, method, includeAdjacentKey)`: tránh sinh lại `variants(of:)` 3 lần và
  /// `extendedVariants(of:)` 2 lần trên một lần nhấn Space.
  final class VariantCache {
    let chars: [Character]
    let method: TypingMethods
    let includeAdjacentKey: Bool
    let hasUppercase: Bool

    private var cachedClassic: [Variant]?
    private var cachedClassicKeys: Set<String>?
    private var cachedExtended: [Variant]?

    init(chars: [Character], method: TypingMethods, includeAdjacentKey: Bool) {
      self.chars = chars
      self.method = method
      self.includeAdjacentKey = includeAdjacentKey
      self.hasUppercase = chars.contains(where: \.isUppercase)
    }

    func classic() -> [Variant] {
      if let cachedClassic { return cachedClassic }
      let v = KeySpaceCorrector.variants(
        of: chars,
        markKeys: KeySpaceCorrector.markKeys(for: method),
        doubledMarks: KeySpaceCorrector.doubledMarkLetters(for: method))
      cachedClassic = v
      return v
    }

    func classicKeys() -> Set<String> {
      if let cachedClassicKeys { return cachedClassicKeys }
      let c = classic()
      var set = Set<String>()
      set.reserveCapacity(c.count)
      for item in c { set.insert(KeySpaceCorrector.normalizedKeyID(item.keys, hasUppercase: hasUppercase)) }
      cachedClassicKeys = set
      return set
    }

    func extended() -> [Variant] {
      if let cachedExtended { return cachedExtended }
      let v = KeySpaceCorrector.extendedVariants(
        of: chars, method: method, includeAdjacentKey: includeAdjacentKey)
      cachedExtended = v
      return v
    }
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
    typer: PrefixTyper? = nil,
    cache: VariantCache? = nil
  ) -> [(word: String, edit: Edit)] {
    let chars = cache?.chars ?? Array(keys)
    guard chars.count >= 2, chars.count <= maxDeepTierKeys else { return [] }
    let typer = typer ?? PrefixTyper(chars, method: method, env: env)
    assert(typer.base == chars)
    let session = cache ?? VariantCache(
      chars: chars, method: method, includeAdjacentKey: includeAdjacentKey)
    assert(session.chars == chars && session.method == method && session.includeAdjacentKey == includeAdjacentKey)
    let hasUpper = session.hasUppercase
    let classic = session.classic()
    let ext = session.extended()
    var seenKeys = session.classicKeys()
    seenKeys.reserveCapacity(seenKeys.count + ext.count + 1)
    seenKeys.insert(normalizedKeyID(chars, hasUppercase: hasUpper))
    for v in ext { seenKeys.insert(normalizedKeyID(v.keys, hasUppercase: hasUpper)) }
    let originalLower = normalizedWordKey(original, hasUppercase: hasUpper || original.contains(where: \.isUppercase))
    var seenWords = hasUpper || excluding.contains(where: { $0.contains(where: \.isUppercase) })
      ? Set(excluding.map(\.nfcLowercased))
      : excluding
    var out: [(word: String, edit: Edit)] = []
    func emit(_ buffer: WordBuffer, _ edit: Edit) {
      let word = PrefixTyper.nfc(buffer.transformed)
      let wordLower = normalizedWordKey(word, hasUppercase: hasUpper)
      guard !word.isEmpty, wordLower != originalLower, seenWords.insert(wordLower).inserted else { return }
      out.append((word, edit))
    }

    for (i, letter) in chars.count <= maxInsertKeyKeys ? insertions(into: chars) : [] {
      var v = chars
      v.insert(letter, at: i)
      guard seenKeys.insert(normalizedKeyID(v, hasUppercase: hasUpper)).inserted, let b = typer.liveBuffer(v) else { continue }
      emit(b, .insertKey)
    }

    // Lỗi kép: biến thể tầng mở rộng của từng bản bỏ phím lặp, gõ theo tiền tố của bản đó
    // (cùng thứ tự `repeatPlusVariants`). Hết `repeatPlus` của mọi bản rồi mới tới `repeatInsert`
    // (đắt hơn): cùng một chữ giữ loại sửa rẻ hơn.
    let bases = classic.filter { $0.edit.isHalfFix }
    var baseTypers: [PrefixTyper?] = Array(repeating: nil, count: bases.count)
    for (n, base) in bases.enumerated() {
      for v in extendedVariants(of: base.keys, method: method, includeAdjacentKey: includeAdjacentKey)
      where seenKeys.insert(normalizedKeyID(v.keys, hasUppercase: hasUpper)).inserted {
        if baseTypers[n] == nil { baseTypers[n] = PrefixTyper(base.keys, engine: typer.engine, env: env) }
        if let b = baseTypers[n]!.liveBuffer(v.keys) { emit(b, .repeatPlus) }
      }
    }
    for (n, base) in bases.enumerated() where base.keys.count <= maxRepeatInsertBaseKeys {
      var baseLetters: [Character]?
      for (i, letter) in insertions(into: base.keys) {
        var v = base.keys
        v.insert(letter, at: i)
        guard seenKeys.insert(normalizedKeyID(v, hasUppercase: hasUpper)).inserted else { continue }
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
    typer: PrefixTyper? = nil,
    cache: VariantCache? = nil
  ) -> (variants: [(word: String, edit: Edit)], original: String) {
    let chars = cache?.chars ?? Array(keys)
    assert(typer == nil || typer!.base == chars)
    if chars.count < 2 || (!extended && basic != nil) {
      let original = knownOriginal ?? typer?.original ?? typed(chars, method: method, env: env)
      return (chars.count >= 2 ? basic ?? [] : [], original)
    }
    // Engine không giữ trạng thái giữa các lần gõ (trạng thái nằm trong `WordBuffer`), và mọi
    // biến thể một bước chung tiền tố với `keys`: gõ theo tiền tố (`PrefixTyper`).
    let typer = typer ?? PrefixTyper(chars, method: method, env: env)
    let original = knownOriginal ?? typer.original
    let session = cache ?? VariantCache(
      chars: chars, method: method, includeAdjacentKey: includeAdjacentKey)

    let hasUpper = session.hasUppercase
    let originalLower = normalizedWordKey(original, hasUppercase: hasUpper || original.contains(where: \.isUppercase))
    var indexByWord: [String: Int] = [:]
    var out: [(word: String, edit: Edit)] = []
    var all: [Variant]
    if extended {
      let classicKeys = session.classicKeys()
      let extra = session.extended().filter { !classicKeys.contains(normalizedKeyID($0.keys, hasUppercase: hasUpper)) }
      if let basic {
        // Kết quả tầng cơ bản đã gõ sẵn (cùng `keys`): chỉ gõ thêm biến thể mở rộng.
        out = basic
        indexByWord.reserveCapacity(basic.count + extra.count)
        for (i, item) in basic.enumerated() {
          indexByWord[normalizedWordKey(item.word, hasUppercase: hasUpper)] = i
        }
        all = extra
      } else {
        all = session.classic() + extra
        indexByWord.reserveCapacity(all.count)
      }
    } else {
      all = session.classic()
      indexByWord.reserveCapacity(all.count)
    }
    for v in all {
      let word = typer.typed(v.keys)
      let wordLower = normalizedWordKey(word, hasUppercase: hasUpper)
      guard !word.isEmpty, wordLower != originalLower else { continue }
      if let i = indexByWord[wordLower] {
        if v.edit < out[i].edit { out[i].edit = v.edit }
        continue
      }
      indexByWord[wordLower] = out.count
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
    return PrefixTyper.nfc(buffer.transformed)
  }
}
