import Foundation
@testable import VKeyCore

/// Mã hoá một âm tiết tiếng Việt (chữ thường, NFC) thành chuỗi phím chuẩn Telex / VNI.
///
/// Cố ý ĐỘC LẬP với mã sản phẩm: chỉ dựa vào phân rã Unicode NFD (U+0302 mũ,
/// U+0306 trăng, U+031B móc, năm dấu thanh U+0301/0300/0309/0303/0323 và `đ`),
/// không dùng bảng `TiengViet.QuyTacDatDau/QuyTacDatMu`, để ảnh chụp vàng không
/// kiểm mã đang sửa bằng chính nó.
enum SyllableKeyEncoder {
  enum Variant {
    /// Telex chuẩn: phím thanh ở CUỐI âm tiết (`tiengs`... → `tieengs`).
    case telexStandard
    /// Telex, phím thanh đặt ngay SAU cụm nguyên âm, trước phụ âm cuối (`tieesng`).
    case telexToneAfterVowel
    /// VNI chuẩn: số mũ/móc/trăng/đ ngay sau chữ, số thanh 1–5 ở cuối.
    case vniStandard
  }

  /// Một chữ cái gốc của âm tiết cùng các dấu của nó.
  private struct Letter {
    var base: Character  // chữ Latin không dấu (hoặc `d` cho `đ`)
    var circumflex = false
    var breve = false
    var horn = false
    var stroke = false  // đ
    var tone: Character?  // khoá thanh Telex: s f r x j
    var vniTone: Character?  // khoá thanh VNI: 1..5

    var isVowel: Bool { "aeiouy".contains(base) }
  }

  private static let toneKeys: [UInt32: (telex: Character, vni: Character)] = [
    0x0301: ("s", "1"),  // sắc
    0x0300: ("f", "2"),  // huyền
    0x0309: ("r", "3"),  // hỏi
    0x0303: ("x", "4"),  // ngã
    0x0323: ("j", "5"),  // nặng
  ]

  private static func letters(of syllable: String) -> [Letter] {
    var result: [Letter] = []
    for scalar in syllable.decomposedStringWithCanonicalMapping.unicodeScalars {
      switch scalar.value {
      case 0x0302: result[result.count - 1].circumflex = true
      case 0x0306: result[result.count - 1].breve = true
      case 0x031B: result[result.count - 1].horn = true
      case let v where toneKeys[v] != nil:
        result[result.count - 1].tone = toneKeys[v]!.telex
        result[result.count - 1].vniTone = toneKeys[v]!.vni
      case 0x0111:  // đ
        var l = Letter(base: "d")
        l.stroke = true
        result.append(l)
      default:
        result.append(Letter(base: Character(scalar)))
      }
    }
    return result
  }

  /// Phím chuẩn của `syllable`. `capitalizeFirst` viết hoa phím đầu tiên.
  static func keys(for syllable: String, variant: Variant, capitalizeFirst: Bool = false) -> String {
    let letters = letters(of: syllable)
    let isTelex = variant != .vniStandard
    var keys: [Character] = []
    var tones: [Character] = []
    // Vị trí (trong `keys`) ngay sau nguyên âm cuối — nơi đặt phím thanh ở biến thể thứ hai.
    var afterLastVowel = 0

    for letter in letters {
      keys.append(letter.base)
      if letter.stroke {
        keys.append(isTelex ? "d" : "9")
      } else if letter.circumflex {
        keys.append(isTelex ? letter.base : "6")  // â ê ô
      } else if letter.breve {
        keys.append(isTelex ? "w" : "8")  // ă
      } else if letter.horn {
        keys.append(isTelex ? "w" : "7")  // ơ ư
      }
      if letter.isVowel { afterLastVowel = keys.count }
      if let t = isTelex ? letter.tone : letter.vniTone { tones.append(t) }
    }

    if variant == .telexToneAfterVowel {
      keys.insert(contentsOf: tones, at: afterLastVowel)
    } else {
      keys.append(contentsOf: tones)
    }
    if capitalizeFirst, let first = keys.first {
      keys[0] = Character(String(first).uppercased())
    }
    return String(keys)
  }
}
