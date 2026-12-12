import Foundation

@testable import VKeyCore

/// Mã hoá phím + tiêm MỘT lỗi gõ, dùng chung cho các bộ đo tự sửa (`TypoSyntheticMeasurementTests`,
/// `TypoRealTextMeasurementTests`). Chuyển nguyên văn từ bộ đo tổng hợp, không đổi hành vi: vị trí lỗi
/// chọn tất định theo `seed`, nên `/tmp/vkey-typo-synth-cases.tsv` phải trùng từng dòng trước / sau.
enum TypoInjection {
  struct Keyed {
    let keys: [Character]
    let isMark: [Bool]
    var letterIndices: [Int] { keys.indices.filter { !isMark[$0] } }
    var markIndices: [Int] { keys.indices.filter { isMark[$0] } }
  }

  static func encode(_ syllable: String, method: TypingMethods) -> Keyed {
    let keys = Array(
      SyllableKeyEncoder.keys(for: syllable, variant: method == .VNI ? .vniStandard : .telexStandard))
    var marks = [Bool](repeating: false, count: keys.count)
    for i in keys.indices {
      if method == .VNI {
        marks[i] = keys[i].isNumber
      } else if keys[i] == "w" {
        marks[i] = true
      } else if i > 0, keys[i] == keys[i - 1], "aeod".contains(keys[i]) {
        marks[i] = true  // phím thứ hai của aa / ee / oo / dd
      } else if i == keys.count - 1, i > 0, "sfrxj".contains(keys[i]) {
        marks[i] = true  // phím thanh (Telex chuẩn: luôn ở cuối)
      }
    }
    return Keyed(keys: keys, isMark: marks)
  }

  /// Thứ tự là thứ tự ca trong tệp ca: loại mới chỉ thêm ở CUỐI để các ca cũ giữ nguyên.
  enum Kind: String, CaseIterable {
    case dup, omit, omitMark, swap, adjacent, extra, dupPlus
    /// Gõ thừa phím kề QWERTY ngay SAU một phím dấu (ngón trỏ phải trượt khỏi `j` sang `h` / `k`,
    /// khỏi `f` sang `g`…): `donj` → `donjk`, `thowif` → `thowifg` — mẫu lỗi thật trong nhật ký
    /// tự sửa mà `extra` (chỉ chèn sau chữ cái) không sinh ra. Chỉ Telex: phím số VNI không có
    /// phím kề chữ cái trong `QwertyNeighbors`.
    case extraMark
  }

  /// Tiêm một lỗi loại `kind`; vị trí chọn tất định theo `seed`. `nil` khi không áp dụng được.
  static func inject(_ kind: Kind, into k: Keyed, seed: Int) -> String? {
    let keys = k.keys
    let n = keys.count
    guard n > 0 else { return nil }
    var out: [Character]
    switch kind {
    case .dup:
      let i = seed % n
      out = keys
      out.insert(keys[i], at: i + 1)
    case .omit:
      let cand = k.letterIndices
      guard n > 1, !cand.isEmpty else { return nil }
      out = keys
      out.remove(at: cand[seed % cand.count])
    case .omitMark:
      let cand = k.markIndices
      guard n > 1, !cand.isEmpty else { return nil }
      out = keys
      out.remove(at: cand[seed % cand.count])
    case .swap:
      let cand = (0..<max(n - 1, 0)).filter { keys[$0] != keys[$0 + 1] }
      guard !cand.isEmpty else { return nil }
      let i = cand[seed % cand.count]
      out = keys
      out.swapAt(i, i + 1)
    case .adjacent:
      let cand = k.letterIndices.filter { !QwertyNeighbors.neighbors(of: keys[$0]).isEmpty }
      guard !cand.isEmpty else { return nil }
      let i = cand[seed % cand.count]
      let near = QwertyNeighbors.neighbors(of: keys[i])
      out = keys
      out[i] = near[(seed + i) % near.count]
    case .extra:
      let cand = k.letterIndices.filter { !QwertyNeighbors.neighbors(of: keys[$0]).isEmpty }
      guard !cand.isEmpty else { return nil }
      let i = cand[seed % cand.count]
      let near = QwertyNeighbors.neighbors(of: keys[i])
      out = keys
      out.insert(near[(seed + i) % near.count], at: i + 1)
    case .extraMark:
      let cand = k.markIndices.filter { !QwertyNeighbors.neighbors(of: keys[$0]).isEmpty }
      guard !cand.isEmpty else { return nil }
      let i = cand[seed % cand.count]
      let near = QwertyNeighbors.neighbors(of: keys[i])
      out = keys
      out.insert(near[(seed + i) % near.count], at: i + 1)
    case .dupPlus:
      guard n >= 2 else { return nil }
      let dropCand = k.markIndices.isEmpty ? k.letterIndices : k.markIndices
      guard !dropCand.isEmpty else { return nil }
      let b = dropCand[(seed * 3 + 1) % dropCand.count]
      let others = keys.indices.filter { $0 != b }
      guard !others.isEmpty else { return nil }
      let a = others[seed % others.count]
      out = []
      for i in keys.indices {
        if i == b { continue }
        out.append(keys[i])
        if i == a { out.append(keys[i]) }
      }
    }
    guard !out.isEmpty, out != keys else { return nil }
    return String(out)
  }
}
