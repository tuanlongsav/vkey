//
//  TiengVietParser+TypoRepair.swift
//  VKeyCore
//
//  Các luật tự sửa lỗi thứ tự phím trong khi phân tích âm tiết (`ei→ie`, `ou→uo`,
//  `aoi→oai`, `ao+C→oa+C`, `gn→ng` và phím thanh gõ sớm trước nguyên âm).
//  Tách từ `TiengVietParser.swift` để phần phân tích âm vị thuần tách bạch với sửa lỗi suy diễn.
//

import Foundation

extension TiengVietParser {
  /// Helper dùng chung cho 4 rule swap nguyên âm (`ei→ie`, `ou→uo`, `aoi→oai`, `ao+C→oa+C`).
  private static func trySwapVowel(
    into result: inout ThanhPhanTieng,
    swappedVowel: [Character],
    tail: ArraySlice<Character>,
    shouldCommit: (ThanhPhanTieng) -> Bool = { $0.conLai.isEmpty }
  ) {
    var reparsed = ThanhPhanTieng()
    reparsed.nguyenAm = swappedVowel
    parseDuoiSauNguyenAm(result: &reparsed, remaining: tail)
    guard shouldCommit(reparsed) else { return }
    result.nguyenAm = reparsed.nguyenAm
    result.phuAmCuoi = reparsed.phuAmCuoi
    result.conLai = reparsed.conLai
    result.chuaNguyenAmUO = isNguyenAmUO(result.nguyenAm)
  }

  /// Auto-correct common adjacent-key ordering mistakes before validation.
  static func applyTypoCorrections(
    to result: inout ThanhPhanTieng,
    originalInput: [Character],
    options: EngineOptions
  ) {
    // Fast path: âm tiết đã sạch và không cần recovery → không rule nào có thể fire.
    if !result.nguyenAm.isEmpty,
       result.conLai.isEmpty,
       !TiengVietValidator.needsRecovery(result, options: options) {
      return
    }

    let isForeign = startsWithForeignConsonant(result.phuAmDau)

    // "veit" -> "viet"
    if !isForeign,
       result.nguyenAm.count == 1,
       equalsLowerASCII(result.nguyenAm[0], 0x65), // 'e'
       result.phuAmCuoi.isEmpty,
       let firstLeftover = result.conLai.first,
       equalsLowerASCII(firstLeftover, 0x69)       // 'i'
    {
      trySwapVowel(
        into: &result,
        swappedVowel: [firstLeftover, result.nguyenAm[0]],
        tail: result.conLai.dropFirst()
      )
    }

    // "bous" -> "buos" (guard prefix EN `sou`→`source` + không nuốt phụ âm cuối như "opu")
    if !isForeign,
       result.nguyenAm.count == 1,
       equalsLowerASCII(result.nguyenAm[0], 0x6F), // 'o'
       result.phuAmCuoi.isEmpty,
       let firstLeftover = result.conLai.first,
       equalsLowerASCII(firstLeftover, 0x75)       // 'u'
    {
      let tail = result.conLai.dropFirst()
      let englishOuPrefix = tail.isEmpty && TiengViet.isEnglishOuTypoInProgress(originalInput)
      if !englishOuPrefix {
        trySwapVowel(
          into: &result,
          swappedVowel: [firstLeftover, result.nguyenAm[0]],
          tail: tail
        )
      }
    }

    // "haois" -> "hoais"
    if !isForeign,
       result.nguyenAm.count == 2,
       equalsLowerASCII(result.nguyenAm[0], 0x61), // 'a'
       equalsLowerASCII(result.nguyenAm[1], 0x6F), // 'o'
       result.phuAmCuoi.isEmpty,
       let firstLeftover = result.conLai.first,
       equalsLowerASCII(firstLeftover, 0x69)       // 'i'
    {
      trySwapVowel(
        into: &result,
        swappedVowel: [result.nguyenAm[1], result.nguyenAm[0], firstLeftover],
        tail: result.conLai.dropFirst()
      )
    }

    // "haoc" -> "hoac" (chặn camelCase "DaoTao" bằng guard hoa/thường ở phụ âm cuối)
    if !isForeign,
       result.nguyenAm.count == 2,
       equalsLowerASCII(result.nguyenAm[0], 0x61), // 'a'
       equalsLowerASCII(result.nguyenAm[1], 0x6F), // 'o'
       (!result.phuAmCuoi.isEmpty || !result.conLai.isEmpty)
    {
      let oChar = result.nguyenAm[1]
      var tailChars: [Character] = []
      tailChars.reserveCapacity(result.phuAmCuoi.count + result.conLai.count)
      tailChars.append(contentsOf: result.phuAmCuoi)
      tailChars.append(contentsOf: result.conLai)
      trySwapVowel(
        into: &result,
        swappedVowel: [oChar, result.nguyenAm[0]],
        tail: tailChars[...]
      ) { reparsed in
        let capitalBoundary = (reparsed.phuAmCuoi.first?.isUppercase ?? false) && oChar.isLowercase
        return !reparsed.phuAmCuoi.isEmpty && reparsed.conLai.isEmpty && !capitalBoundary
      }
    }

    // "phuowgn" -> "phuong"
    if result.phuAmCuoi.isEmpty,
       result.conLai.count >= 2,
       equalsLowerASCII(result.conLai[0], 0x67), // 'g'
       equalsLowerASCII(result.conLai[1], 0x6E)  // 'n'
    {
      let gChar = result.conLai[0]
      let nChar = result.conLai[1]
      result.phuAmCuoi = [
        nChar.isUppercase ? "N" : "n",
        gChar.isUppercase ? "G" : "g",
      ]
      result.conLai = Array(result.conLai.dropFirst(2))
    }

    // Rule 5: Misplaced tone-mark auto-correction (e.g. "thfi" -> "thì", "trfong" -> "trồng")
    if result.nguyenAm.isEmpty || !result.conLai.isEmpty
      || TiengVietValidator.needsRecovery(result, options: options)
    {
      let initialLen = TiengViet.phuAmDauTrie(allowedZWJF: options.allowedZWJF)
        .longestPrefixLength(in: originalInput[...])
      let matchedInitial = initialLen > 0 ? Array(originalInput.prefix(initialLen)) : []
      let doDaiPhuAmDau = startsWithForeignConsonant(matchedInitial) ? 0 : initialLen

      var toneIndex: Int? = nil
      if doDaiPhuAmDau < originalInput.count {
        for i in doDaiPhuAmDau..<originalInput.count {
          if TiengViet.toneForKey(originalInput[i], method: options.typingMethod) != nil {
            toneIndex = i
            break
          }
        }
      }

      if let index = toneIndex, index > 0, index < originalInput.count - 1 {
        let foundTone = TiengViet.toneForKey(originalInput[index], method: options.typingMethod)
        var strippedChars = originalInput
        strippedChars.remove(at: index)

        if let tone = foundTone, !strippedChars.isEmpty {
          let tempResult = rawParse(strippedChars, allowedZWJF: options.allowedZWJF)
          if !tempResult.nguyenAm.isEmpty && tempResult.conLai.isEmpty
            && !TiengVietValidator.needsRecovery(tempResult, options: options)
          {
            result.phuAmDau = tempResult.phuAmDau
            result.nguyenAm = tempResult.nguyenAm
            result.phuAmCuoi = tempResult.phuAmCuoi
            result.conLai = tempResult.conLai
            result.chuaNguyenAmUO = tempResult.chuaNguyenAmUO
            result.viTriDauMu = tempResult.viTriDauMu
            result.viTriDauThanh = tempResult.viTriDauThanh
            result.uuTienDauThanh = tone
          }
        }
      }
    }
  }
}
