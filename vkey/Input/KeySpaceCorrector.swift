//
//  KeySpaceCorrector.swift
//  vkey
//
//  Sửa lỗi gõ nhầm ở không gian PHÍM (không phải không gian chữ): thử mọi biến thể
//  một bước của chuỗi phím thô — bỏ một phím, đảo hai phím kề — gõ lại từng biến thể
//  bằng engine thật, giữ những kết quả là âm tiết thật. Thuần Foundation.
//

import Foundation

enum KeySpaceCorrector {
  /// Các âm tiết thật (`isReal`) thu được khi gõ lại biến thể một bước phím của `keys`.
  /// Thứ tự: bỏ phím từ trái sang phải, rồi đảo cặp kề từ trái sang phải; khử trùng
  /// (theo chuỗi NFC), không gồm kết quả của chính `keys`, tối đa `limit` phần tử.
  static func candidates(
    keys: String,
    method: TypingMethods,
    env: TypingEnvironment,
    isReal: (String) -> Bool,
    limit: Int = 3
  ) -> [String] {
    guard limit > 0 else { return [] }
    let chars = Array(keys)
    guard chars.count >= 2 else { return [] }

    var variants: [[Character]] = []
    for i in chars.indices {
      var v = chars
      v.remove(at: i)
      variants.append(v)
    }
    for i in 0..<(chars.count - 1) where chars[i] != chars[i + 1] {
      var v = chars
      v.swapAt(i, i + 1)
      variants.append(v)
    }

    let original = typed(chars, method: method, env: env)
    var seenKeys: Set<String> = [keys]
    var seen: Set<String> = [original]
    var result: [String] = []
    for v in variants {
      let variantKeys = String(v)
      guard seenKeys.insert(variantKeys).inserted else { continue }
      let word = typed(v, method: method, env: env)
      guard !word.isEmpty, seen.insert(word).inserted, isReal(word) else { continue }
      result.append(word)
      if result.count >= limit { break }
    }
    return result
  }

  /// Gõ `keys` vào một `WordBuffer` mới, trả `transformed` (NFC).
  private static func typed(_ keys: [Character], method: TypingMethods, env: TypingEnvironment) -> String {
    let engine: TypingMethod = method == .Telex ? Telex() : VNI()
    var buffer = WordBuffer()
    buffer.newWord()
    for c in keys { buffer.push(char: c, engine: engine, env: env) }
    return buffer.transformed.precomposedStringWithCanonicalMapping
  }
}
