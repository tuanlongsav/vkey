//
//  KeySpaceCorrector.swift
//  vkey
//
//  Sửa lỗi gõ nhầm ở không gian PHÍM (không phải không gian chữ): thử mọi biến thể
//  một bước của chuỗi phím thô — bỏ một phím, gộp chuỗi phím trùng, đảo hai phím kề —
//  gõ lại từng biến thể bằng engine thật, giữ những kết quả là âm tiết thật. Thuần Foundation.
//

import Foundation

public enum KeySpaceCorrector {
  /// Loại sửa đã áp lên chuỗi phím. Thứ tự khai báo = độ "rẻ" giảm dần (gõ thừa phím
  /// trùng là lỗi hay gặp nhất, đảo phím ít gặp hơn).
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

    public static func < (lhs: Edit, rhs: Edit) -> Bool { lhs.rawValue < rhs.rawValue }

    /// Gõ thừa phím trùng (`dropDuplicate`, `collapseRun`).
    public var isRepeatedKey: Bool { self == .collapseRun || self == .dropDuplicate }
  }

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

  /// Mọi biến thể một bước của `chars`, khử trùng theo chuỗi phím (giữ loại sửa rẻ nhất).
  /// Thứ tự: bỏ phím trái → phải, đảo cặp kề trái → phải, rồi gộp chuỗi phím trùng.
  public static func variants(of chars: [Character], markKeys: Set<Character> = []) -> [Variant] {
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
      let duplicate = (i > 0 && lowered[i - 1] == lowered[i])
        || (i + 1 < chars.count && lowered[i + 1] == lowered[i])
        || (i > 1 && lowered[i - 2] == lowered[i] && markKeys.contains(lowered[i - 1])
            && !markKeys.contains(lowered[i]))
      add(v, duplicate ? .dropDuplicate : .dropKey)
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
    return ordered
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
  /// Bỏ chữ rỗng và chữ trùng kết quả của chính `keys`; giữ thứ tự `variants(of:)`.
  public static func typedVariants(
    keys: String,
    method: TypingMethods,
    env: TypingEnvironment
  ) -> [(word: String, edit: Edit)] {
    let chars = Array(keys)
    guard chars.count >= 2 else { return [] }
    let original = typed(chars, method: method, env: env)
    var indexByWord: [String: Int] = [:]
    var out: [(word: String, edit: Edit)] = []
    for v in variants(of: chars, markKeys: markKeys(for: method)) {
      let word = typed(v.keys, method: method, env: env)
      guard !word.isEmpty, word != original else { continue }
      if let i = indexByWord[word] {
        if v.edit < out[i].edit { out[i].edit = v.edit }
        continue
      }
      indexByWord[word] = out.count
      out.append((word, v.edit))
    }
    return out
  }

  /// Gõ `keys` vào một `WordBuffer` mới, trả `transformed` (NFC).
  public static func typed(_ keys: [Character], method: TypingMethods, env: TypingEnvironment) -> String {
    let engine = method.makeEngine()
    var buffer = WordBuffer()
    buffer.newWord()
    for c in keys { buffer.push(char: c, engine: engine, env: env) }
    return buffer.transformed.precomposedStringWithCanonicalMapping
  }
}
