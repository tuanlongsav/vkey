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

  /// `a` và `b` (chữ thường) là hai phím chữ kề nhau.
  public static func areAdjacent(_ a: Character, _ b: Character) -> Bool {
    map[a]?.contains(b) ?? false
  }

  /// Các chữ kề `c` (giữ hoa / thường của `c`); rỗng với ký tự không phải chữ QWERTY.
  public static func neighbors(of c: Character) -> [Character] {
    let lower = Character(c.lowercased())
    guard let near = map[lower] else { return [] }
    return c.isUppercase ? near.map { Character($0.uppercased()) } : near
  }
}
