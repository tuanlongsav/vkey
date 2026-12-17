//
//  TiengVietValidator.swift
//  VKeyCore
//
//  Kiểm tra tính hợp lệ của âm tiết tiếng Việt
//

import Foundation

/// TiengVietValidator - Kiểm tra cấu trúc âm tiết tiếng Việt (pure Foundation).
enum TiengVietValidator {

  // MARK: - Bảng phụ âm hợp lệ

  static let ValidPhuAmCuoi: Set<String> = Set(TiengViet.PhuAmCuoi)

  static let ValidInitials: Set<String> = Set(TiengViet.PhuAmDon + TiengViet.PhuAmGhep + ["đ"])

  private static let ValidInitialsWithZWJF: Set<String> =
    ValidInitials.union(TiengViet.PhuAmDonNuocNgoai)

  // MARK: - Bảng cặp nguyên âm hợp lệ (Inclusion Vowel Pairs)

  static let ValidVowelPairs: Set<String> = [
    "ai", "ao", "au", "ay",
    "ei", "eo", "eu",
    "ia", "ie", "iu",
    "oa", "oe", "oi",
    "ua", "ue", "ui", "uo", "uy", "uu",
    "ye",
    "ou", "yu", "ya",
    // Telex intermediate states:
    "aa", "ee", "oo",
  ]

  // MARK: - Bảng kết hợp nguyên âm + phụ âm cuối hợp lệ

  static let ValidVowelEndings: [String: Set<String>] = [
    // Nguyên âm đơn
    "a": ["c", "ch", "m", "n", "ng", "nh", "p", "t", "k"],
    "ă": ["c", "m", "n", "ng", "p", "t", "k"],
    "â": ["c", "m", "n", "ng", "p", "t"],
    "e": ["c", "m", "n", "ng", "p", "t"],
    "ê": ["c", "ch", "m", "n", "nh", "p", "t"],
    "i": ["c", "ch", "m", "n", "nh", "p", "t"],
    "o": ["c", "m", "n", "ng", "p", "t"],
    "ô": ["c", "m", "n", "ng", "p", "t"],
    "ơ": ["m", "n", "p", "t"],
    "u": ["c", "m", "n", "ng", "p", "t"],
    "ư": ["c", "m", "n", "ng", "p", "t", "k"],
    "y": ["c", "ch", "m", "n", "nh", "p", "t"],

    // Nguyên âm ghép CÓ THỂ có phụ âm cuối
    "iê": ["c", "m", "n", "ng", "p", "t"],
    "ie": ["c", "m", "n", "ng", "p", "t"],
    "uô": ["c", "m", "n", "ng", "p", "t"],
    "uo": ["c", "m", "n", "ng", "p", "t"],
    "ươ": ["c", "m", "n", "ng", "p", "t", "k"],
    "oa": ["c", "ch", "m", "n", "ng", "nh", "p", "t"],
    "oă": ["c", "m", "n", "ng", "p", "t"],
    "oe": ["c", "m", "n", "ng", "p", "t"],
    "oo": ["c", "n", "ng"],
    "io": ["p", "t"],
    "iô": ["t"],
    "uâ": ["n", "ng", "t"],
    "uê": ["c", "ch", "n", "nh"],
    "ue": ["c", "ch", "n", "nh"],
    "uy": ["c", "ch", "n", "nh", "p", "t"],
    "uyê": ["n", "t"],
    "uye": ["n", "t"],
    "yê": ["m", "n", "ng", "p", "t"],
    "ye": ["m", "n", "ng", "p", "t"],

    // Nguyên âm ghép/ba KHÔNG có phụ âm cuối
    "ai": [], "ao": [], "au": [], "ay": [], "âu": [], "ây": [],
    "eo": [], "eu": [], "êu": [], "ia": [], "iu": [], "oi": [], "ôi": [], "ơi": [],
    "ua": [], "ui": [], "uu": [], "ưa": [], "ưi": [], "ưu": [], "uơ": [],
    "ieu": [], "iêu": [], "yeu": [], "yêu": [],
    "oai": [], "oao": [], "oay": [], "oeo": [],
    "uay": [], "uây": [], "uoi": [], "uôi": [], "uou": [], "ươi": [], "ươu": [],
    "uya": [], "uyu": [],
  ]

  /// Nhân âm tiết (≥ 2 nguyên âm) hợp lệ SAU khi đã đặt dấu mũ/móc/trăng.
  static let NhanCoDauMuHopLe: Set<String> = [
    "iê", "yê", "uô", "uâ", "uê", "uyê", "âu", "ây", "ôi", "êu",
    "uôi", "iêu", "yêu", "uây",
    "ươ", "uơ", "ươi", "ươu", "ưa", "ưi", "ưu", "ơi",
    "oă",
  ]

  static let InvalidVowelCombinations: Set<String> = [
    "ae", "ea", "ey", "iy", "yi", "yo", "yu",
  ]

  // MARK: - Phụ âm cuối tắc (thanh nhập)

  static let PhuAmCuoiTac: Set<String> = ["c", "ch", "p", "t", "k"]
  static let ThanhKhongDiVoiAmTac: Set<DauThanh> = [.huyen, .hoi, .nga]

  // MARK: - Phương thức kiểm tra

  static func needsRecovery(
    _ thanhPhan: ThanhPhanTieng,
    dauMu: DauMu = .khongMu,
    dauThanh: DauThanh = .bang,
    options: EngineOptions = .default
  ) -> Bool {
    // Tính một lần dùng chung cho Rule 2 và Rule 4.
    let initial: String? = thanhPhan.phuAmDau.isEmpty
      ? nil
      : loweredString(thanhPhan.phuAmDau)

    // Rule 2: Valid Initial
    if let initial {
      let allowed = options.allowedZWJF ? ValidInitialsWithZWJF : ValidInitials
      if !allowed.contains(initial) {
        return true
      }
    }

    // Rule 3: All Chars Parsed (conLai must be empty, with typo correction exceptions)
    if !thanhPhan.conLai.isEmpty {
      // Transient trailing "g" so the next "n" can correct "gn" -> "ng".
      if thanhPhan.conLai.count == 1,
         TiengVietParser.equalsLowerASCII(thanhPhan.conLai[0], 0x67), // 'g'
         !thanhPhan.nguyenAm.isEmpty,
         thanhPhan.phuAmCuoi.isEmpty
      {
        return false
      }

      // Kéo dài nguyên âm kiểu chat sau khi âm tiết đã mang dấu mũ/móc ("chưaaa").
      if thanhPhan.phuAmCuoi.isEmpty,
         dauMu != .khongMu,
         let nguyenAmCuoi = thanhPhan.nguyenAm.last?.lowercased(),
         thanhPhan.conLai.allSatisfy({ $0.lowercased() == nguyenAmCuoi })
      {
        return false
      }

      // Phím đầu đơn lẻ chờ gõ tắt phụ âm đầu nhanh (f→ph, j→gi) khi allowedZWJF tắt:
      // độc lập với `autoTypoCorrection` để QuickTelex không hỏng khi tắt tự sửa khi đang gõ.
      if options.typingMethod == .Telex,
         options.quickConsonants,
         !options.allowedZWJF,
         thanhPhan.phuAmDau.isEmpty,
         thanhPhan.nguyenAm.isEmpty,
         thanhPhan.conLai.count == 1,
         let firstConLai = thanhPhan.conLai.first,
         QuickTelex.isQuickInitialCandidate(firstConLai, options: options)
      {
        return false
      }

      // Transient trailing tone mark key when autoTypoCorrection is on (theo đúng kiểu gõ).
      if options.autoTypoCorrection,
         thanhPhan.nguyenAm.isEmpty,
         thanhPhan.conLai.count == 1,
         let firstConLai = thanhPhan.conLai.first {
        if TiengViet.toneForKey(firstConLai, method: options.typingMethod) != nil {
          return false
        }
      }

      return true
    }

    // Rule 4: Spelling Rules
    if let initial, let firstVowelChar = thanhPhan.nguyenAm.first {
      let firstVowel: Character = if let b = firstVowelChar.asciiValue {
        Character(UnicodeScalar((b >= 65 && b <= 90) ? (b &+ 32) : b))
      } else {
        firstVowelChar.lowercased().first ?? firstVowelChar
      }
      switch initial {
      case "c":
        if firstVowel == "e" || firstVowel == "i" || firstVowel == "y" { return true }
      case "k", "gh", "ngh":
        if firstVowel == "a" || firstVowel == "o" || firstVowel == "u" { return true }
      case "g":
        if firstVowel == "e" { return true }
      case "ng":
        if firstVowel == "e" || firstVowel == "i" { return true }
      default:
        break
      }
    }

    // Tính `nguyenAm` (chữ thường) và `nhanSauDauMu` (lười, tối đa 1 lần) dùng chung cho Rule 5–7.
    let nguyenAm = loweredString(thanhPhan.nguyenAm)
    var cachedNhanSauDauMu: String?
    func nhanSauDauMuLowered() -> String {
      if let cachedNhanSauDauMu { return cachedNhanSauDauMu }
      let v = dauMu == .khongMu
        ? nguyenAm
        : TiengVietTransformer.nhanSauDauMu(thanhPhanTieng: thanhPhan, dauMu: dauMu).lowercased()
      cachedNhanSauDauMu = v
      return v
    }

    // Rule 5: Valid Final Consonant & Vowel Ending Combination
    if !thanhPhan.phuAmCuoi.isEmpty {
      let phuAmCuoi = loweredString(thanhPhan.phuAmCuoi)

      if !ValidPhuAmCuoi.contains(phuAmCuoi) {
        return true
      }

      if !isValidVowelEnding(
        nguyenAm: nguyenAm, transformedVowel: nhanSauDauMuLowered(), phuAmCuoi: phuAmCuoi)
      {
        return true
      }

      // Rule 5b (thanh nhập)
      if PhuAmCuoiTac.contains(phuAmCuoi) && ThanhKhongDiVoiAmTac.contains(dauThanh) {
        return true
      }
    }

    let dangChoDaoAO = dauMu == .muNgua && thanhPhan.phuAmCuoi.isEmpty && nguyenAm == "ao"

    // Rule 5c: không có vần ăi/ăo/ău/ăy
    if dauMu == .muNgua, thanhPhan.nguyenAm.count > 1,
       let nguyenAmDau = thanhPhan.nguyenAm.first,
       TiengVietParser.equalsLowerASCII(nguyenAmDau, 0x61), // 'a'
       !dangChoDaoAO
    {
      return true
    }

    // Rule 6: Valid Vowel Pattern (Inclusion Vowel Pairs)
    if thanhPhan.nguyenAm.count > 1 {
      var idx = nguyenAm.startIndex
      var next = nguyenAm.index(after: idx)
      while next < nguyenAm.endIndex {
        let end = nguyenAm.index(after: next)
        if !ValidVowelPairs.contains(String(nguyenAm[idx..<end])) {
          return true
        }
        idx = next
        next = end
      }
    }

    if InvalidVowelCombinations.contains(nguyenAm) {
      return true
    }

    // Rule 7: nhân âm tiết SAU khi áp dấu mũ phải là vần có thật.
    if dauMu != .khongMu, thanhPhan.nguyenAm.count >= 2, !dangChoDaoAO {
      if !NhanCoDauMuHopLe.contains(nhanSauDauMuLowered()) {
        return true
      }
    }

    return false
  }

  /// Luật thanh nhập (Rule 5b).
  static func viPhamThanhNhap(_ thanhPhan: ThanhPhanTieng, dauThanh: DauThanh) -> Bool {
    guard !thanhPhan.phuAmCuoi.isEmpty else { return false }
    let phuAmCuoi = loweredString(thanhPhan.phuAmCuoi)
    return PhuAmCuoiTac.contains(phuAmCuoi) && ThanhKhongDiVoiAmTac.contains(dauThanh)
  }

  // MARK: - Phương thức nội bộ

  private static func isValidVowelEnding(
    nguyenAm: String,
    transformedVowel: String,
    phuAmCuoi: String
  ) -> Bool {
    if let validEndings = ValidVowelEndings[transformedVowel] {
      return validEndings.contains(phuAmCuoi)
    }

    if let validEndings = ValidVowelEndings[nguyenAm] {
      return validEndings.contains(phuAmCuoi)
    }

    return ValidPhuAmCuoi.contains(phuAmCuoi)
  }

  /// Hạ chữ thường cho `[Character]` qua stdlib đã tối ưu (không tốn vòng lặp `-Onone`).
  @inline(__always)
  private static func loweredString(_ chars: [Character]) -> String {
    chars.isEmpty ? "" : String(chars).lowercased()
  }
}
