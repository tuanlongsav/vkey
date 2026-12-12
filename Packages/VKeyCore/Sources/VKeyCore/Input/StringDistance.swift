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
    var d = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
    for i in 0...a.count { d[i][0] = i }
    for j in 0...b.count { d[0][j] = j }
    for i in 1...a.count {
      for j in 1...b.count {
        let cost = a[i - 1] == b[j - 1] ? 0 : 1
        var best = min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + cost)
        if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] {
          best = min(best, d[i - 2][j - 2] + 1)
        }
        d[i][j] = best
      }
    }
    return d[a.count][b.count]
  }
}
