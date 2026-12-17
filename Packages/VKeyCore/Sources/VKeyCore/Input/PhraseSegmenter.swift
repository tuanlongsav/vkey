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
    let (score, lastLength) = solve(words, phraseFrequency: phraseFrequency)
    return Segmentation(score: score[words.count], lastSegmentLength: lastLength[words.count])
  }

  /// Trả về danh sách các đoạn (1–4 âm tiết) theo cách chia DP tối ưu của `words` (trái → phải).
  /// Dùng cho `MeaningfulUsageModel` để chỉ ghi nhận cụm theo ranh giới từ ghép/cụm có nghĩa,
  /// tránh đẻ cặp xuyên ranh giới (`"học sinh giỏi môn toán"` → `["học sinh giỏi", "môn toán"]`).
  public static func segments(_ words: [String], phraseFrequency: ([String]) -> Int) -> [[String]] {
    guard !words.isEmpty else { return [] }
    let (_, lastLength) = solve(words, phraseFrequency: phraseFrequency)
    var out: [[String]] = []
    var end = words.count
    while end > 0 {
      let len = max(1, min(end, lastLength[end]))
      out.append(Array(words[(end - len)..<end]))
      end -= len
    }
    return out.reversed()
  }

  /// Hoà điểm: ưu tiên đoạn cuối dài hơn (âm tiết cuối nằm trong cụm).
  @inline(__always)
  fileprivate static func shouldPrefer(
    candidate total: Double, length: Int, over best: Double, currentLength: Int
  ) -> Bool {
    total > best + 1e-9 || (abs(total - best) <= 1e-9 && length > currentLength)
  }

  private static func solve(
    _ words: [String],
    phraseFrequency: ([String]) -> Int
  ) -> (score: [Double], lastLength: [Int]) {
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
        if shouldPrefer(candidate: total, length: length, over: score[end], currentLength: lastLength[end]) {
          score[end] = total
          lastLength[end] = length
        }
      }
    }
    return (score, lastLength)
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

  /// Bộ chấm điểm biên tái sử dụng tiền tố ngữ cảnh (`context`) cho nhiều ứng viên liên tiếp:
  /// chỉ giải DP phần `context` MỘT lần (đồng thời cho tần suất thật và tần suất sàn), rồi với
  /// mỗi ứng viên chỉ chạy thêm `1 + following.count` bước DP và gọi `phraseFrequency` MỘT lần
  /// mỗi lát cắt — khớp tuyệt đối với hai lần gọi `gain(full)` + `gain(floor)`.
  public struct ContextGainEvaluator {
    private let context: [String]
    private let fullPrefix: [Double]
    private let floorPrefix: [Double]

    public init(context: [String], phraseFrequency: ([String]) -> Int) {
      self.context = context
      let n = context.count
      var full = [Double](repeating: 0, count: n + 1)
      var floor = [Double](repeating: 0, count: n + 1)
      if n >= 2 {
        for end in 1...n {
          full[end] = full[end - 1]
          floor[end] = floor[end - 1]
          var lastFull = 1
          var lastFloor = 1
          let longest = min(PhraseSegmenter.maxPhraseLength, end)
          guard longest >= 2 else { continue }
          for length in 2...longest {
            let freq = phraseFrequency(Array(context[(end - length)..<end]))
            guard freq > 0 else { continue }
            let fullTotal = full[end - length] + PhraseSegmenter.phraseValue(length: length, frequency: freq)
            if PhraseSegmenter.shouldPrefer(candidate: fullTotal, length: length, over: full[end], currentLength: lastFull) {
              full[end] = fullTotal
              lastFull = length
            }
            let floorTotal = floor[end - length] + PhraseSegmenter.phraseValue(length: length, frequency: 100)
            if PhraseSegmenter.shouldPrefer(candidate: floorTotal, length: length, over: floor[end], currentLength: lastFloor) {
              floor[end] = floorTotal
              lastFloor = length
            }
          }
        }
      }
      self.fullPrefix = full
      self.floorPrefix = floor
    }

    public func gain(
      of candidate: String,
      before following: [String] = [],
      phraseFrequency: ([String]) -> Int
    ) -> (fullGain: Double, floorGain: Double, floorPhraseLength: Int) {
      let n = context.count
      guard n > 0 || !following.isEmpty else { return (0, 0, 1) }

      // Đường gõ xuôi (`following.isEmpty`): chỉ cần 1 bước `end = n + 1`, không sao chép
      // `fullPrefix` / `floorPrefix` hay nối mảng `words`.
      if following.isEmpty {
        var bestFull = fullPrefix[n]
        var bestFloor = floorPrefix[n]
        var lastFull = 1
        var lastFloor = 1
        let longest = min(PhraseSegmenter.maxPhraseLength, n + 1)
        if longest >= 2 {
          var slice: [String] = []
          slice.reserveCapacity(longest)
          for length in 2...longest {
            let start = n + 1 - length
            slice.removeAll(keepingCapacity: true)
            for idx in start..<n { slice.append(context[idx]) }
            slice.append(candidate)
            let freq = phraseFrequency(slice)
            guard freq > 0 else { continue }
            let fullTotal = fullPrefix[start] + PhraseSegmenter.phraseValue(length: length, frequency: freq)
            if PhraseSegmenter.shouldPrefer(candidate: fullTotal, length: length, over: bestFull, currentLength: lastFull) {
              bestFull = fullTotal
              lastFull = length
            }
            let floorTotal = floorPrefix[start] + PhraseSegmenter.phraseValue(length: length, frequency: 100)
            if PhraseSegmenter.shouldPrefer(candidate: floorTotal, length: length, over: bestFloor, currentLength: lastFloor) {
              bestFloor = floorTotal
              lastFloor = length
            }
          }
        }
        return (
          fullGain: max(0, bestFull - fullPrefix[n]),
          floorGain: max(0, bestFloor - floorPrefix[n]),
          floorPhraseLength: lastFloor
        )
      }

      let totalCount = n + 1 + following.count
      var words = context
      words.reserveCapacity(totalCount)
      words.append(candidate)
      words.append(contentsOf: following)

      var full = fullPrefix
      full.reserveCapacity(totalCount + 1)
      var floor = floorPrefix
      floor.reserveCapacity(totalCount + 1)

      var lastFloor = 1
      for end in (n + 1)...totalCount {
        var bestFull = full[end - 1]
        var bestFloor = floor[end - 1]
        var lastFull = 1
        lastFloor = 1
        let longest = min(PhraseSegmenter.maxPhraseLength, end)
        if longest >= 2 {
          for length in 2...longest {
            let freq = phraseFrequency(Array(words[(end - length)..<end]))
            guard freq > 0 else { continue }
            let fullTotal = full[end - length] + PhraseSegmenter.phraseValue(length: length, frequency: freq)
            if PhraseSegmenter.shouldPrefer(candidate: fullTotal, length: length, over: bestFull, currentLength: lastFull) {
              bestFull = fullTotal
              lastFull = length
            }
            let floorTotal = floor[end - length] + PhraseSegmenter.phraseValue(length: length, frequency: 100)
            if PhraseSegmenter.shouldPrefer(candidate: floorTotal, length: length, over: bestFloor, currentLength: lastFloor) {
              bestFloor = floorTotal
              lastFloor = length
            }
          }
        }
        full.append(bestFull)
        floor.append(bestFloor)
      }

      return (
        fullGain: max(0, full[totalCount] - full[n]),
        floorGain: max(0, floor[totalCount] - floor[n]),
        floorPhraseLength: lastFloor
      )
    }
  }
}
