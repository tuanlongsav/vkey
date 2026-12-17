//
//  Trie.swift
//  VKeyCore
//
//  Data structure for fast prefix matching.
//
//  Supports an optional case-insensitive mode: when enabled, all inserts and
//  lookups are normalised to lowercase. `longestPrefixLength(in:)` returns the
//  matched prefix length on the original input string/slice so callers can slice
//  while preserving the user's exact casing.
//

import Foundation

final class TrieNode {
  /// Đường nhanh cho 26 chữ cái ASCII thường `'a'...'z'` (toàn bộ bảng phụ âm / nguyên âm
  /// trong `TiengViet` đều là chữ ASCII thường): tránh cấp phát `ch.lowercased()` và băm
  /// `Character` ở mỗi phím gõ.
  var asciiChildren: [TrieNode?] = Array(repeating: nil, count: 26)
  var children: [Character: TrieNode] = [:]
  var isEndOfWord: Bool = false
  /// Original (non-folded) word stored at this terminal node.
  var value: String?

  @inline(__always)
  func child(forLowerASCII byte: UInt8) -> TrieNode? {
    asciiChildren[Int(byte &- 97)]
  }

  @inline(__always)
  func getOrCreateChild(forLowerASCII byte: UInt8) -> TrieNode {
    let idx = Int(byte &- 97)
    if let existing = asciiChildren[idx] { return existing }
    let created = TrieNode()
    asciiChildren[idx] = created
    return created
  }
}

final class Trie {
  private let root = TrieNode()
  private let caseInsensitive: Bool

  init(caseInsensitive: Bool = false) {
    self.caseInsensitive = caseInsensitive
  }

  /// Insert a string into the Trie.
  /// In case-insensitive mode the lookup key is folded to lowercase but the
  /// stored `value` keeps the original casing.
  func insert(_ word: String) {
    var current = root
    for char in fold(word) {
      if let b = char.asciiValue, b >= 97, b <= 122 {
        current = current.getOrCreateChild(forLowerASCII: b)
      } else {
        if let existing = current.children[char] {
          current = existing
        } else {
          let created = TrieNode()
          current.children[char] = created
          current = created
        }
      }
    }
    current.isEndOfWord = true
    current.value = word
  }

  /// Find the longest prefix of `text` that exists in the Trie.
  /// Returns the matched word with the stored casing from `insert(_:)`.
  func findLongestPrefix(in text: String) -> String? {
    var current = root
    var longestMatch: String?

    for char in fold(text) {
      if let nextNode = step(from: current, foldedChar: char) {
        current = nextNode
        if current.isEndOfWord {
          longestMatch = current.value
        }
      } else {
        break
      }
    }
    return longestMatch
  }

  /// Find the character count of the longest prefix of `text` that exists in the Trie.
  /// Preserves input indexing so callers can slice `text.prefix(len)` with exact input casing.
  func longestPrefixLength(in text: String) -> Int {
    var current = root
    var longestLen = 0
    var index = 0

    for ch in text {
      index &+= 1
      guard let next = stepRaw(from: current, char: ch) else { break }
      current = next
      if current.isEndOfWord { longestLen = index }
    }
    return longestLen
  }

  /// Overload cụ thể (không generic, không gọi hàm phụ trong vòng lặp) cho `ArraySlice<Character>`
  /// của `TiengVietParser` — nhanh cả ở bản Debug `-Onone`.
  func longestPrefixLength(in chars: ArraySlice<Character>) -> Int {
    var current = root
    var longestLen = 0
    var index = 0

    for ch in chars {
      index &+= 1
      if let b = ch.asciiValue {
        let lookupByte = (caseInsensitive && b >= 65 && b <= 90) ? (b &+ 32) : b
        if lookupByte >= 97, lookupByte <= 122 {
          guard let next = current.asciiChildren[Int(lookupByte &- 97)] else { break }
          current = next
        } else {
          let key: Character = lookupByte == b ? ch : Character(UnicodeScalar(lookupByte))
          guard let next = current.children[key] else { break }
          current = next
        }
      } else if caseInsensitive {
        var matched = true
        for foldedChar in ch.lowercased() {
          if let next = step(from: current, foldedChar: foldedChar) {
            current = next
          } else {
            matched = false
            break
          }
        }
        guard matched else { break }
      } else {
        guard let next = current.children[ch] else { break }
        current = next
      }
      if current.isEndOfWord { longestLen = index }
    }
    return longestLen
  }

  /// Exact-match lookup. Returns true if `word` was previously inserted.
  func contains(_ word: String) -> Bool {
    var current = root
    for char in fold(word) {
      guard let next = step(from: current, foldedChar: char) else { return false }
      current = next
    }
    return current.isEndOfWord
  }

  // MARK: - Internal

  @inline(__always)
  private func stepRaw(from node: TrieNode, char ch: Character) -> TrieNode? {
    if let b = ch.asciiValue {
      let lookupByte = (caseInsensitive && b >= 65 && b <= 90) ? (b &+ 32) : b
      if lookupByte >= 97, lookupByte <= 122 {
        return node.child(forLowerASCII: lookupByte)
      }
      let key: Character = lookupByte == b ? ch : Character(UnicodeScalar(lookupByte))
      return node.children[key]
    }
    if caseInsensitive {
      var cur = node
      for foldedChar in ch.lowercased() {
        guard let next = step(from: cur, foldedChar: foldedChar) else { return nil }
        cur = next
      }
      return cur
    }
    return node.children[ch]
  }

  @inline(__always)
  private func step(from node: TrieNode, foldedChar: Character) -> TrieNode? {
    if let b = foldedChar.asciiValue, b >= 97, b <= 122 {
      return node.child(forLowerASCII: b)
    }
    return node.children[foldedChar]
  }

  private func fold(_ s: String) -> [Character] {
    caseInsensitive ? Array(s.lowercased()) : Array(s)
  }
}
