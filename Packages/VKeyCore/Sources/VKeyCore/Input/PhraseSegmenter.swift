//
//  PhraseSegmenter.swift
//  VKeyCore
//
//  Chia chuỗi âm tiết vừa gõ thành các cụm có nghĩa (từ ghép / thành ngữ 2–4 âm tiết trong
//  từ điển tự sửa) bằng quy hoạch động, chọn cách chia có tổng điểm cao nhất. Âm tiết lẻ
//  không có điểm; cụm dài và cụm hay gặp có điểm cao hơn.
//
//  Ứng viên sửa cho từ đang gõ được chấm bằng ĐIỂM BIÊN: điểm cách chia tốt nhất của
//  [ngữ cảnh + ứng viên] trừ điểm cách chia tốt nhất của riêng ngữ cảnh. Nhờ vậy ứng viên
//  chỉ được cộng khi nó mở một cụm mới hoặc nối dài một cụm đang mở; khi âm tiết trước đã
//  thuộc một cụm trọn vẹn ("học sinh"), ứng viên ghép với âm tiết đó ("sinh viên") phải
//  phá cụm cũ nên gần như không được cộng — cụm cũ "đóng", từ mới bắt đầu cụm mới.
//

import Foundation

public enum PhraseSegmenter {
  /// Số âm tiết tối đa của một cụm.
  public static let maxPhraseLength = 4
  /// Điểm cho mỗi âm tiết thêm vào cụm (cụm 2 âm tiết ở tần suất sàn = 2, như điểm
  /// bigram cũ; cụm 3 = 4; cụm 4 = 6).
  public static let lengthWeight = 2.0
  /// Điểm cho mỗi đơn vị Zipf của cụm trên mức sàn (Zipf 1).
  public static let frequencyWeight = 0.25
  /// Điểm biên tối thiểu để coi ứng viên đã "khớp cụm" (`ContextMatch` ≥ `.bigram`).
  public static let minimumMatchGain = 1.0

  public struct Segmentation: Equatable {
    /// Tổng điểm cách chia tốt nhất.
    public let score: Double
    /// Số âm tiết của đoạn chứa âm tiết cuối (1 = âm tiết cuối đứng lẻ).
    public let lastSegmentLength: Int
  }

  /// Điểm một cụm `length` âm tiết có tần suất `frequency` (Zipf × 100, sàn 100).
  public static func phraseValue(length: Int, frequency: Int) -> Double {
    let zipf = Double(max(frequency, 100)) / 100
    return lengthWeight * Double(length - 1) + frequencyWeight * (zipf - 1)
  }

  /// Cách chia tốt nhất của `words`. `phraseFrequency`: tần suất cụm (2–4 âm tiết), `0` khi
  /// không phải cụm.
  public static func best(_ words: [String], phraseFrequency: ([String]) -> Int) -> Segmentation {
    guard !words.isEmpty else { return Segmentation(score: 0, lastSegmentLength: 0) }
    var score = [Double](repeating: 0, count: words.count + 1)
    var lastLength = [Int](repeating: 1, count: words.count + 1)
    for end in 1...words.count {
      score[end] = score[end - 1]
      lastLength[end] = 1
      let longest = min(maxPhraseLength, end)
      guard longest >= 2 else { continue }
      for length in 2...longest {
        let frequency = phraseFrequency(Array(words[(end - length)..<end]))
        guard frequency > 0 else { continue }
        let total = score[end - length] + phraseValue(length: length, frequency: frequency)
        // Hoà điểm: ưu tiên đoạn cuối dài hơn (âm tiết cuối nằm trong cụm).
        if total > score[end] + 1e-9 || abs(total - score[end]) <= 1e-9 && length > lastLength[end] {
          score[end] = total
          lastLength[end] = length
        }
      }
    }
    return Segmentation(score: score[words.count], lastSegmentLength: lastLength[words.count])
  }

  /// Điểm biên của `candidate` sau `context` (cũ → mới), kèm độ dài đoạn cuối của cách chia.
  /// `following`: các từ đã gõ ngay SAU ứng viên (sửa ngược); khi có, độ dài trả về là của
  /// đoạn chứa từ sau cuối — ≥ `following.count + 1` nghĩa là ứng viên cùng cụm với chúng.
  /// `contextScore`: điểm `best(context)` (bên gọi tính một lần cho mọi ứng viên; từ sau
  /// đứng lẻ không có điểm nên không cộng vào).
  public static func gain(
    of candidate: String,
    after context: [String],
    before following: [String] = [],
    contextScore: Double,
    phraseFrequency: ([String]) -> Int
  ) -> (gain: Double, phraseLength: Int) {
    guard !context.isEmpty || !following.isEmpty else { return (0, 1) }
    let seg = best(context + [candidate] + following, phraseFrequency: phraseFrequency)
    return (max(0, seg.score - contextScore), seg.lastSegmentLength)
  }
}
