//
//  QwertyNeighbors.swift
//  VKeyCore
//
//  Phím chữ kề nhau trên bàn phím QWERTY (cùng hàng ±1, hàng trên / dưới theo độ lệch
//  của bàn phím thật) — cho loại sửa "gõ nhầm phím bên cạnh" của `KeySpaceCorrector`.
//

import Foundation

public enum QwertyNeighbors {
  private static let rows: [[Character]] = [
    Array("qwertyuiop"),
    Array("asdfghjkl"),
    Array("zxcvbnm"),
  ]

  /// Chữ thường → các chữ thường kề nó.
  public static let map: [Character: [Character]] = {
    var result: [Character: [Character]] = [:]
    for (r, row) in rows.enumerated() {
      for (i, key) in row.enumerated() {
        var near: [Character] = []
        func add(_ row: Int, _ index: Int) {
          guard rows.indices.contains(row), rows[row].indices.contains(index) else { return }
          near.append(rows[row][index])
        }
        add(r, i - 1)
        add(r, i + 1)
        // Hàng dưới lệch phải so với hàng trên: phím trên của (r, i) là (r−1, i) và (r−1, i+1),
        // phím dưới là (r+1, i−1) và (r+1, i).
        add(r - 1, i)
        add(r - 1, i + 1)
        add(r + 1, i - 1)
        add(r + 1, i)
        result[key] = near
      }
    }
    return result
  }()

  /// Bảng bit `a`–`z`: bit `j` của phần tử `i` bật khi chữ thứ `i` kề chữ thứ `j` — tra không băm
  /// `Character` (`KeySpaceCorrector.variants` hỏi ở gần mọi vị trí phím, GĐ22).
  private static let adjacencyBits: [UInt32] = {
    var bits = [UInt32](repeating: 0, count: 26)
    let a = Character("a").asciiValue!
    for (key, near) in map {
      for n in near { bits[Int(key.asciiValue! - a)] |= 1 << UInt32(n.asciiValue! - a) }
    }
    return bits
  }()

  /// `a` và `b` (chữ thường) là hai phím chữ kề nhau.
  public static func areAdjacent(_ a: Character, _ b: Character) -> Bool {
    guard let x = a.asciiValue, let y = b.asciiValue, x >= 97, x <= 122, y >= 97, y <= 122 else {
      return false
    }
    return adjacencyBits[Int(x - 97)] & (1 << UInt32(y - 97)) != 0
  }

  /// Các chữ kề `c` (giữ hoa / thường của `c`); rỗng với ký tự không phải chữ QWERTY.
  public static func neighbors(of c: Character) -> [Character] {
    let lower = Character(c.lowercased())
    guard let near = map[lower] else { return [] }
    return c.isUppercase ? near.map { Character($0.uppercased()) } : near
  }
}
