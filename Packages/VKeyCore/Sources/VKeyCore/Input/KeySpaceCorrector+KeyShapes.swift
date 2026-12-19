//
//  KeySpaceCorrector+KeyShapes.swift
//  VKeyCore
//
//  Phân loại hình dạng chuỗi phím thô cho tự sửa (phím lặp, phụ âm đầu lặp,
//  viết tắt khi chat, tiếng lóng đuôi `k`).
//

import Foundation

extension KeySpaceCorrector {
  /// Cụm hai phụ âm đầu từ hợp lệ của tiếng Việt (`ngh` mở đầu bằng `ng`).
  private static let validInitialPairs: Set<String> = ["ch", "gh", "kh", "ng", "nh", "ph", "th", "tr"]

  /// Phụ âm đầu của tiếng Việt viết bằng chữ cái thường (không gồm `đ` = `dd`), dài trước.
  private static let teenCodeInitials = [
    "ngh", "ng", "nh", "ch", "gh", "gi", "kh", "ph", "qu", "th", "tr",
    "b", "c", "d", "g", "h", "k", "l", "m", "n", "p", "q", "r", "s", "t", "v", "x",
  ]
  /// Phím thô dài nhất còn coi là tiếng lóng chat đuôi `k` (`looksLikeTeenCodeK`).
  static let teenCodeKMaxKeys = 5
  /// Số nguyên âm tối đa trước `k` (`looksLikeTeenCodeK`). Teen-code đuôi `k` chỉ có một nguyên
  /// âm (`hok`, `bik`, `luk`); hai nguyên âm (`theok`, `coik`, `laok`) thường là gõ thừa phím
  /// `k` kề `o` / `i` — cho tới hai nguyên âm thì câu thật mất thêm 6 ca đúng (GĐ10).
  static let teenCodeKMaxVowels = 1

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

  /// Phụ âm đầu của phím thô có một chữ gõ lặp liền nhau (`ccas`, `llai`, `khhac`, `trren`,
  /// `ngguoif`): tiếng Việt không có phụ âm đầu đôi, nên đây gần như chắc chắn là gõ lặp phím.
  /// Phụ âm đầu = các chữ cái phụ âm đứng trước nguyên âm đầu tiên (Telex: cả `w`, tức "ư").
  /// Telex `dd` là cách gõ "đ" (và `ddd` là "dd" trơn), không tính; VNI gõ "đ" bằng `d9` nên
  /// `dd` vẫn là gõ lặp.
  public static func hasDoubledInitialConsonant(_ raw: String, method: TypingMethods) -> Bool {
    let lowered = Array(raw.lowercased())
    var onsetEnd = 0
    while onsetEnd < lowered.count, lowered[onsetEnd].isASCII, lowered[onsetEnd].isLetter,
          !"aeiouy".contains(lowered[onsetEnd]), !(method != .VNI && lowered[onsetEnd] == "w") {
      onsetEnd += 1
    }
    // Phải còn nguyên âm sau phụ âm đầu (`mm`, `ntn` không phải chữ gõ lặp).
    guard onsetEnd < lowered.count else { return false }
    for i in 0..<max(onsetEnd - 1, 0) where lowered[i] == lowered[i + 1] {
      if method != .VNI, lowered[i] == "d" { continue }
      return true
    }
    return false
  }

  /// Phím thô có dạng chữ viết tắt khi chat: không có nguyên âm (`mng`, `bnh`, `ntn`) mà cũng
  /// không có phím dấu (`hcj`, `tcs`, VNI `th7c1` là chữ Việt quên nguyên âm), hoặc mở đầu bằng
  /// hai phụ âm không thành phụ âm đầu (`hqua`, `tgian`, `lquan`, `nma`). Telex: phím dấu thanh
  /// chen giữa hai phụ âm là gõ dấu sớm, không phải chữ của âm tiết (`pjhast` → "phát": cặp
  /// đầu là `ph`); phím dấu đứng trước nguyên âm thì vẫn là chữ (`tsao` vẫn là viết tắt).
  static func looksLikeAbbreviation(_ raw: String, method: TypingMethods) -> Bool {
    var letters = Array(raw.lowercased())
    func isVowel(_ c: Character) -> Bool {
      "aeiouy".contains(c) || (method != .VNI && c == "w")
    }
    func isConsonant(_ c: Character) -> Bool { c.isASCII && c.isLetter && !isVowel(c) }
    guard letters.contains(where: isVowel) else {
      let hasMarkKey = method == .VNI
        ? letters.contains(where: \.isNumber)
        : letters.count >= 3 && "sfrxj".contains(letters[letters.count - 1])
      return !hasMarkKey
    }
    if method != .VNI, letters.count >= 3, isConsonant(letters[0]), "sfrxj".contains(letters[1]),
       isConsonant(letters[2]), validInitialPairs.contains(String([letters[0], letters[2]])) {
      letters.remove(at: 1)
    }
    guard letters.count >= 2, isConsonant(letters[0]), isConsonant(letters[1]),
          letters[0] != letters[1]
    else { return false }
    return !validInitialPairs.contains(String(letters[0...1]))
  }

  /// Phím thô có dạng viết tắt (`looksLikeAbbreviation`) chỉ vì phím thứ hai là phím thừa kề phím
  /// đầu (`lkusc` → "lúc", `nmos` → "nó"): bỏ phím đó thì hết dạng viết tắt. Không gồm viết tắt
  /// thật có phụ âm thứ ba (`mng`: bỏ `n` còn `mg`, vẫn là viết tắt).
  static func isAbbreviationOnlyByNeighborSlip(_ raw: String, method: TypingMethods) -> Bool {
    let letters = Array(raw.lowercased())
    guard letters.count >= 3, QwertyNeighbors.areAdjacent(letters[1], letters[0]),
          looksLikeAbbreviation(raw, method: method)
    else { return false }
    var rest = letters
    rest.remove(at: 1)
    return !looksLikeAbbreviation(String(rest), method: method)
  }

  /// Phím thô có dạng tiếng lóng chat đuôi `k` (teen-code): phụ âm đầu hợp lệ (hoặc không có) +
  /// MỘT nguyên âm + `k` cuối — nên không có phím dấu (VNI: không phím số) —, tối đa `teenCodeKMaxKeys` phím — `hok` (không), `thik` (thích), `bik` (biết), `mik`
  /// (mình), `luk` (lúc). Tiếng Việt không có âm cuối `k`, nên chữ gõ ra không có thật và mọi
  /// sửa phỏng đoán đều "thấy" một chữ gần đó (`em` + `hok` → "họ" đổi phím kề `k`→`j`, `anh` +
  /// `thik` → "thi" bỏ phím); người gõ thì không gõ sai. Chỉ sửa tất định (phím lặp, chính tả
  /// phụ âm đầu) còn được tự áp (`CommitPolicy.allowsTeenCodeKFix`). Cái giá: gõ thừa `k` sau
  /// chữ một nguyên âm (`chok` → "cho", `chik` → "chim") cũng không còn được sửa xuôi.
  public static func looksLikeTeenCodeK(_ raw: String, method: TypingMethods) -> Bool {
    let s = raw.lowercased()
    guard s.count >= 3, s.count <= teenCodeKMaxKeys, s.hasSuffix("k"), s.allSatisfy(\.isASCII)
    else { return false }
    let body = s.dropLast()
    let initial = teenCodeInitials.first { body.hasPrefix($0) && body.count > $0.count } ?? ""
    let vowels = body.dropFirst(initial.count)
    return !vowels.isEmpty && vowels.count <= teenCodeKMaxVowels
      && vowels.allSatisfy { "aeiouy".contains($0) }
  }

  /// Sửa `raw` thành `word` bằng `edit` chỉ là đọc nhầm một chữ viết tắt khi chat: chèn chữ vào
  /// phím thô dạng viết tắt (`mng` → "mang", `bnh` → "binh"), hoặc bỏ PHÍM ĐẦU của nó (`hqua`
  /// → "qua", `tgian` → "gian": phím đầu là chữ đầu của từ trước). Gõ thừa phím kề thì phím
  /// thừa đi sau phím định gõ (`tgrowj` → "trợ", `hgai` → "hai"), nên vẫn được sửa.
  public static func isAbbreviationMisread(raw: String, word: String, edit: Edit, method: TypingMethods) -> Bool {
    guard edit == .insertKey || edit == .dropKey || edit == .dropAdjacentExtra
            || edit == .dropNeighborExtra,
          looksLikeAbbreviation(raw, method: method)
    else { return false }
    if edit == .insertKey { return true }
    guard let first = raw.lowercased().first else { return false }
    return word.vietnameseFolded.first != first
  }
}
