//
//  TiengVietParser.swift
//  VKeyCore
//
//  Hàm thuần phân tích âm tiết tiếng Việt (Pure parsing functions).
//  Các luật tự sửa lỗi thứ tự phím (`applyTypoCorrections`) nằm riêng ở
//  `TiengVietParser+TypoRepair.swift`.
//

import Foundation

/// TiengVietParser - Hàm thuần phân tích, không có side effects.
///
/// Chuyển đổi mảng ký tự chưa có dấu thành cấu trúc ThanhPhanTieng.
/// Quy trình: Phụ âm đầu → Nguyên âm → Phụ âm cuối → Phần dư.
enum TiengVietParser {

  // MARK: - API chính

  static func parse(
    _ chuKhongDau: [Character],
    autoTypoCorrection: Bool = true,
    allowedZWJF: Bool = true,
    typingMethod: TypingMethods = .Telex
  ) -> ThanhPhanTieng {
    var result = rawParse(chuKhongDau, allowedZWJF: allowedZWJF)
    if autoTypoCorrection {
      let options = EngineOptions(
        autoTypoCorrection: autoTypoCorrection,
        allowedZWJF: allowedZWJF,
        typingMethod: typingMethod
      )
      applyTypoCorrections(to: &result, originalInput: chuKhongDau, options: options)
    }
    return result
  }

  /// Phân tích chuỗi ký tự thành các thành phần âm tiết tiếng Việt (không áp dụng sửa lỗi tự động).
  static func rawParse(_ chuKhongDau: [Character], allowedZWJF: Bool = true) -> ThanhPhanTieng {
    var result = ThanhPhanTieng()
    guard !chuKhongDau.isEmpty else { return result }

    var remaining = chuKhongDau[...]

    // Bước 1: Tách phụ âm đầu bằng Trie (giữ nguyên hoa/thường đầu vào)
    let initialLen = TiengViet.phuAmDauTrie(allowedZWJF: allowedZWJF).longestPrefixLength(in: remaining)
    if initialLen > 0 {
      result.phuAmDau = Array(remaining.prefix(initialLen))
      remaining = remaining.dropFirst(initialLen)
    }

    // Tiếp tục với nguyên âm, phụ âm cuối, phần dư
    finishParsing(result: &result, remaining: remaining)

    // Xử lý đặc biệt cho "gi":
    // - Phụ âm "gi": gia, giá, giáng, giữ (gi + nguyên âm)
    // - Phụ âm "g" + nguyên âm "i": gì, gin, giếng, giết (g + i...)
    if result.phuAmDau.count == 2,
       equalsLowerASCII(result.phuAmDau[0], 0x67), // 'g'
       equalsLowerASCII(result.phuAmDau[1], 0x69)  // 'i'
    {
      let iChar = result.phuAmDau[1]

      switch classifyGi(
        iChar: iChar,
        originalVowel: result.nguyenAm,
        originalFinal: result.phuAmCuoi,
        originalLeftover: result.conLai,
        allowedZWJF: allowedZWJF
      ) {
      case .splitG:
        result.phuAmDau = [result.phuAmDau[0]]
        if result.nguyenAm.isEmpty {
          result.nguyenAm = [iChar]
        } else {
          var newRemaining: [Character] = []
          newRemaining.reserveCapacity(1 + result.nguyenAm.count + result.phuAmCuoi.count + result.conLai.count)
          newRemaining.append(iChar)
          newRemaining.append(contentsOf: result.nguyenAm)
          newRemaining.append(contentsOf: result.phuAmCuoi)
          newRemaining.append(contentsOf: result.conLai)
          result.nguyenAm = []
          result.phuAmCuoi = []
          result.conLai = []
          finishParsing(result: &result, remaining: newRemaining[...])
        }

      case .keepGi:
        break
      }
    }

    return result
  }

  // MARK: - Hàm nội bộ dùng chung

  private static func finishParsing(
    result: inout ThanhPhanTieng,
    remaining: ArraySlice<Character>
  ) {
    var remaining = remaining

    // Bước 2: Tách nguyên âm bằng Trie
    let vowelLen = TiengViet.NguyenAmTrie.longestPrefixLength(in: remaining)
    if vowelLen > 0 {
      result.nguyenAm = Array(remaining.prefix(vowelLen))
      result.chuaNguyenAmUO = isNguyenAmUO(result.nguyenAm)
      remaining = remaining.dropFirst(vowelLen)
    }

    // Bước 3–4: Tách phụ âm cuối và phần còn lại
    parseDuoiSauNguyenAm(result: &result, remaining: remaining)
  }

  /// Phân tích PHẦN ĐUÔI đứng sau nguyên âm: chỉ tách phụ âm cuối + phần dư,
  /// KHÔNG tách nguyên âm (tránh ghi đè nguyên âm vừa swap).
  static func parseDuoiSauNguyenAm(
    result: inout ThanhPhanTieng,
    remaining: ArraySlice<Character>
  ) {
    var remaining = remaining

    let finalLen = TiengViet.PhuAmCuoiTrie.longestPrefixLength(in: remaining)
    if finalLen > 0 {
      result.phuAmCuoi = Array(remaining.prefix(finalLen))
      remaining = remaining.dropFirst(finalLen)
    }

    result.conLai = Array(remaining)
  }

  static func isNguyenAmUO(_ nguyenAm: [Character]) -> Bool {
    guard nguyenAm.count >= 2,
          equalsLowerASCII(nguyenAm[0], 0x75), // 'u'
          equalsLowerASCII(nguyenAm[1], 0x6F)  // 'o'
    else { return false }
    if nguyenAm.count == 2 { return true }
    if nguyenAm.count == 3 {
      return equalsLowerASCII(nguyenAm[2], 0x69) || equalsLowerASCII(nguyenAm[2], 0x75) // uoi / uou
    }
    return false
  }

  static func startsWithForeignConsonant(_ phuAmDau: [Character]) -> Bool {
    guard let first = phuAmDau.first else { return false }
    if let b = first.asciiValue {
      let lower = (b >= 65 && b <= 90) ? (b &+ 32) : b
      return lower == 0x7A || lower == 0x77 || lower == 0x6A || lower == 0x66 // z, w, j, f
    }
    guard let lowered = first.lowercased().first else { return false }
    return TiengViet.ForeignConsonants.contains(lowered)
  }

  @inline(__always)
  static func equalsLowerASCII(_ ch: Character, _ targetLowerASCII: UInt8) -> Bool {
    guard let b = ch.asciiValue else { return false }
    return ((b >= 65 && b <= 90) ? (b &+ 32) : b) == targetLowerASCII
  }

  // MARK: - Phân loại "gi"

  private enum GiClassification {
    case splitG
    case keepGi
  }

  private static func classifyGi(
    iChar: Character,
    originalVowel: [Character],
    originalFinal: [Character],
    originalLeftover: [Character],
    allowedZWJF: Bool
  ) -> GiClassification {
    if originalVowel.isEmpty { return .splitG }
    if originalFinal.isEmpty { return .keepGi }

    var candidate: [Character] = []
    candidate.reserveCapacity(1 + originalVowel.count + originalFinal.count + originalLeftover.count)
    candidate.append(iChar)
    candidate.append(contentsOf: originalVowel)
    candidate.append(contentsOf: originalFinal)
    candidate.append(contentsOf: originalLeftover)

    var probe = ThanhPhanTieng()
    finishParsing(result: &probe, remaining: candidate[...])

    let opts = EngineOptions(allowedZWJF: allowedZWJF)
    if !probe.phuAmCuoi.isEmpty && !TiengVietValidator.needsRecovery(probe, options: opts) {
      return .splitG
    }

    return .keepGi
  }
}
