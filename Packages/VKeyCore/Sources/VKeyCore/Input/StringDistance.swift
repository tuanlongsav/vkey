//
//  StringDistance.swift
//  vkey
//
//  Khoảng cách chỉnh sửa giữa hai chuỗi, tính theo `Character` (grapheme).
//

import Foundation

public enum StringDistance {
  /// Levenshtein (chèn / xoá / thay, mỗi phép 1), so sánh theo `Character`.
  public static func levenshtein(_ lhs: String, _ rhs: String) -> Int {
    let a = Array(lhs)
    let b = Array(rhs)
    if a.isEmpty { return b.count }
    if b.isEmpty { return a.count }

    var previous = Array(0...b.count)
    var current = Array(repeating: 0, count: b.count + 1)

    for i in 1...a.count {
      current[0] = i
      for j in 1...b.count {
        let substitution = previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1)
        let insertion = current[j - 1] + 1
        let deletion = previous[j] + 1
        current[j] = min(substitution, insertion, deletion)
      }
      swap(&previous, &current)
    }
    return previous[b.count]
  }

  /// Damerau–Levenshtein bản "căn hàng tối ưu" (chèn / xoá / thay / đảo hai phần tử liền
  /// nhau, mỗi phép 1), so sánh theo `Character`. Dùng đo hai chuỗi phím thô cách nhau mấy
  /// phím (`TypoMissTracker`).
  public static func damerauLevenshtein(_ lhs: String, _ rhs: String) -> Int {
    let a = Array(lhs)
    let b = Array(rhs)
    if a.isEmpty { return b.count }
    if b.isEmpty { return a.count }
    let m = b.count
    var prevPrev = [Int](repeating: 0, count: m + 1)
    var prev = Array(0...m)
    var curr = [Int](repeating: 0, count: m + 1)
    for i in 1...a.count {
      curr[0] = i
      for j in 1...m {
        let cost = a[i - 1] == b[j - 1] ? 0 : 1
        var best = min(prev[j] + 1, curr[j - 1] + 1, prev[j - 1] + cost)
        if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] {
          best = min(best, prevPrev[j - 2] + 1)
        }
        curr[j] = best
      }
      swap(&prevPrev, &prev)
      swap(&prev, &curr)
    }
    return prev[m]
  }
}
