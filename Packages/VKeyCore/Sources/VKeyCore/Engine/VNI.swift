//
//  VNI.swift
//  vkey
//
//  Created by KhanhIceTea on 17/02/2024.
//

import Foundation

/// VNI - Kiểu gõ tiếng Việt sử dụng phím số (1–5 dấu thanh, 6 mũ, 7 móc, 8 trăng, 9 đ).
public class VNI: TypingMethod {

  private static let dTriggerChars: Set<Character> = ["9"]
  private static let simpleCancelSuffixes = ["11", "22", "33", "44", "55", "77", "88"]

  private static let circumflexCancelRules: [(suffix: String, requiredAny: [Character])] = [
    ("66", ["a", "e", "o"]),
  ]

  public var methodKind: TypingMethods { .VNI }

  // MARK: - TypingMethod Protocol

  public func shouldStopProcessing(keyStr: String) -> Bool {
    matchesStopPattern(
      keyStr: keyStr,
      simpleCancelSuffixes: Self.simpleCancelSuffixes,
      dCancelSuffix: "99",
      circumflexCancelRules: Self.circumflexCancelRules
    )
  }

  public func push(
    char: Character,
    state: TiengVietState,
    options: EngineOptions
  ) -> (state: TiengVietState, appliedMark: Bool) {
    var options = options
    options.typingMethod = .VNI
    if let common = tryCommonPushPrefix(
      char: char, state: state, dTriggerChars: Self.dTriggerChars, options: options
    ) {
      return common
    }

    let thanhPhan = state.thanhPhanTieng

    if !thanhPhan.nguyenAm.isEmpty {
      if let tone = TiengViet.VNIToneKeys[char] {
        return (state.withTone(tone), true)
      }

      switch char {
      case "6":
        if thanhPhan.nguyenAmChua1KyTu(mangKyTu: ["a", "A", "o", "O", "e", "E"]) {
          return (state.withMu(.muUp), true)
        }

      case "7":
        if thanhPhan.nguyenAmChua1KyTu(mangKyTu: ["u", "o", "U", "O"]) {
          return applyHornMark(to: state)
        }

      case "8":
        if thanhPhan.nguyenAmChua1KyTu(mangKyTu: ["a", "A"]) {
          return (state.withMu(.muNgua), true)
        }

      default:
        break
      }
    }

    return (state.push(char, options: options), false)
  }
}
