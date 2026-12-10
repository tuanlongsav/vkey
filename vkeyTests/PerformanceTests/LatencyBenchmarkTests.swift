import XCTest
import Defaults
@testable import VKeyCore
@testable import vkey

final class LatencyBenchmarkTests: SpellResetTestCase {
  func testPerformance() throws {
    // This is an example of a performance test case.
    //    self.measure {
    //      for _ in 0...1000 {
    //        telex.clear()
    //        let transformed = telex.transform_text(for: "xin chaof tatas car cacs banj")
    //        assert(transformed == "xin chào tất cả các bạn")
    //      }
    //    }
  }


  // MARK: - 2.0 (C1): Latency Benchmarks
  //
  // Đo thời gian hot-path xử lý ký tự để có baseline cho engine Swift
  // hiện tại + regression gate khi thêm tính năng / port sang Rust (C2).
  //
  // Đọc kết quả trong Xcode Test Navigator — mỗi method hiển thị baseline
  // (set baseline với ⌘+U sau khi run lần đầu để track regression > 10%).
  //
  // Mục tiêu cho 2.0:
  // - parse 1 ký tự (Telex)           ≤ 0.05 ms
  // - full word "tieengs" (7 keys)    ≤ 0.30 ms
  // - 1000 ký tự liên tục             ≤ 50 ms (≈ < 0.05 ms / char)
  // - lexicon lookup (`isEnglishWord`) ≤ 0.02 ms / từ

  /// Xếp hạng tự sửa lúc xuống từ — tầng cơ bản và tầng mở rộng (chèn phím dấu + phím kề,
  /// trường hợp nặng nhất: từ hỏng sau ngữ cảnh 3 từ). Đo Debug 2026-12-04: cơ bản ~0,5 ms,
  /// mở rộng ~1,8 ms / từ (bản phát hành nhanh hơn); ngưỡng 3 ms bắt hồi quy rõ rệt.
  func test_benchmark_typoRanking_basicVsExtended() {
    var env = TypingEnvironment.current
    env.unknownSyllablePolicy = .restoreRaw
    let lookup = TypoCorrector.Lookup.current
    let context = ["một", "con", "người"]
    func perWord(extended: Bool) -> Double {
      let n = 200
      let start = DispatchTime.now().uptimeNanoseconds
      for _ in 0..<n {
        _ = TypoCorrector.rank(
          keys: "nguoif", method: .Telex, env: env, leftContext: context, lookup: lookup, extended: extended)
      }
      return Double(DispatchTime.now().uptimeNanoseconds - start) / Double(n) / 1e6
    }
    _ = perWord(extended: true)  // làm ấm
    let basic = perWord(extended: false)
    let extended = perWord(extended: true)
    print(String(format: "[bench] typoRanking basic %.3f ms, extended %.3f ms / từ", basic, extended))
    XCTAssertLessThan(extended, 3.0, "tầng mở rộng quá chậm (Debug)")
  }

  /// Đường đi dài nhất lúc xuống từ: cả ba tầng (cơ bản → mở rộng → sâu) khi tầng trên không
  /// chắc. Các từ hỏng chọn để buộc chạy tới tầng sâu.
  func test_benchmark_typoRanking_deepTier() {
    let env = TypingEnvironment.current
    let context = ["một", "con"]
    let words = ["nguowf", "ngguoif", "khoqngf"]
    let n = 50
    _ = CommitPolicy.typoRanking(
      rawInput: "nguowf", method: .Telex, env: env, leftContext: context, lookup: { .current }
    ).value()  // làm ấm
    let start = DispatchTime.now().uptimeNanoseconds
    for _ in 0..<n {
      for w in words {
        _ = CommitPolicy.typoRanking(
          rawInput: w, method: .Telex, env: env, leftContext: context, lookup: { .current }
        ).value()
      }
    }
    let perWord = Double(DispatchTime.now().uptimeNanoseconds - start) / Double(n * words.count) / 1e6
    print(String(format: "[bench] typoRanking ba tầng %.3f ms / từ", perWord))
    XCTAssertLessThan(perWord, 10.0, "tầng sâu quá chậm (Debug)")

    // Từ tiếng Anh sau chữ Việt cũng đi qua xếp hạng (được sửa nếu chỉ thiếu phím dấu), nhưng
    // không có tầng sâu; phím thô dài hơn `maxDeepTierKeys` thì tầng sâu tự bỏ, dài hơn
    // `maxInsertKeyKeys` thì không chèn chữ (`nghieengxx`: 10 phím, đủ ba tầng).
    for (w, deep) in [("committee", false), ("presentation", false), ("international", false),
                      ("qwrtzpdfgjkl", true), ("nghieengxx", true)] {
      let s = DispatchTime.now().uptimeNanoseconds
      for _ in 0..<10 {
        _ = CommitPolicy.typoRanking(
          rawInput: w, method: .Telex, env: env, leftContext: ["cuộc", "họp"], lookup: { .current },
          includeDeepTier: deep
        ).value()
      }
      let ms = Double(DispatchTime.now().uptimeNanoseconds - s) / 10 / 1e6
      print(String(format: "[bench] typoRanking %@ %.3f ms", w, ms))
      XCTAssertLessThan(ms, 6.0, "từ dài \(w) quá chậm (Debug)")
    }
  }

  func test_benchmark_telex_singleChar() {
    let processor = InputProcessor(method: .Telex)
    measure {
      for _ in 0..<1000 {
        processor.newWord()
        processor.push(char: "a")
      }
    }
  }

  func test_benchmark_telex_fullWord_tieengs() {
    // "tieengs" → "tiếng" — đầy đủ flow parse + transform + tone mark.
    let processor = InputProcessor(method: .Telex)
    measure {
      for _ in 0..<1000 {
        processor.newWord()
        for c in "tieengs" {
          processor.push(char: c)
        }
      }
    }
  }

  func test_benchmark_vni_fullWord() {
    // "tieng61s" theo VNI cho "tiếng" — so sánh với Telex.
    let processor = InputProcessor(method: .VNI)
    measure {
      for _ in 0..<1000 {
        processor.newWord()
        for c in "tieng61s" {
          processor.push(char: c)
        }
      }
    }
  }

  func test_benchmark_telex_1000chars_continuous() {
    // Simulate gõ liên tục 1000 ký tự — không reset newWord giữa chừng
    // ngoại trừ khi gặp ký tự ngoài. Stress test cho buffer + state.
    let processor = InputProcessor(method: .Telex)
    let text = String(repeating: "tiengs ", count: 143)  // ~1001 chars
    measure {
      processor.newWord()
      for c in text {
        if c == " " {
          processor.newWord()
        } else {
          processor.push(char: c)
        }
      }
    }
  }

  func test_benchmark_lexicon_lookup() {
    let lexicon = LexiconManager.shared
    lexicon.reload()
    let probes = [
      "hello", "world", "tieng", "viet", "good", "morning",
      "the", "quick", "brown", "fox", "jumps", "over", "lazy", "dog",
    ]
    measure {
      for _ in 0..<1000 {
        for word in probes {
          _ = lexicon.isInstantRestoreEnglish(word)
        }
      }
    }
  }

  func test_benchmark_parse_only() {
    // Pure parse stage — strip wrapping I/O. So sánh với Rust core sau khi port.
    measure {
      for _ in 0..<10_000 {
        var state = TiengVietState.empty
        for c in "tieengs" {
          state = state.push(c)
        }
      }
    }
  }

  /// Đo nạp nguội `AutocorrectDictionary` từ bundle (8,8k âm tiết + 77,5k cụm + tiền tố).
  /// Trước tối ưu (~223 ms Debug); khoá ngưỡng hồi quy ở Debug.
  func test_benchmark_autocorrectDictionary_warmUp() {
    let start = DispatchTime.now().uptimeNanoseconds
    let dict = AutocorrectDictionary()
    dict.warmUp()
    let elapsedMs = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
    XCTAssertGreaterThan(dict.phraseFrequency(["thành", "phố"]), 100)
    print(String(format: "[bench] autocorrectDictionary warmUp %.1f ms", elapsedMs))
    XCTAssertLessThan(elapsedMs, 200.0, "nạp AutocorrectDictionary quá chậm (Debug)")
  }

  /// Đo dựng `SyllableIndex` từ từ điển nhúng (7,2k âm tiết → ~75k khoá tiền tố).
  func test_benchmark_syllableIndex_build() {
    let start = DispatchTime.now().uptimeNanoseconds
    let index = SyllableIndex(
      words: EmbeddedLexiconData.vietnameseWords,
      extra: EmbeddedLexiconData.keepVietnameseWords
    )
    let elapsedMs = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
    XCTAssertGreaterThan(index.syllableCount, 7000)
    print(String(format: "[bench] syllableIndex build %.1f ms (%d real, %d reach)",
                 elapsedMs, index.syllableCount, index.reachKeyCount))
    XCTAssertLessThan(elapsedMs, 250.0, "dựng SyllableIndex quá chậm (Debug)")
  }

  /// Đo đường nóng tra từ điển hỗn hợp (Việt/Anh/âm tiết thật/cụm/tiền tố).
  func test_benchmark_dictionary_hotLookups() {
    let lexicon = LexiconManager.shared
    let auto = AutocorrectDictionary.shared
    auto.warmUp()
    let vnProbes = ["việt", "nam", "không", "người", "khỏe", "thành", "phố", "tiếng"]
    let enProbes = ["hello", "swift", "world", "github", "docker", "function", "server", "async"]
    let phraseProbes: [[String]] = [["thành", "phố"], ["học", "sinh"], ["an", "ninh", "mạng"], ["nhà", "nước"]]
    let rounds = 2000

    let start = DispatchTime.now().uptimeNanoseconds
    var sink = 0
    for r in 0..<rounds {
      let vn = vnProbes[r % vnProbes.count]
      let en = enProbes[r % enProbes.count]
      let ph = phraseProbes[r % phraseProbes.count]
      if lexicon.isVietnameseWord(vn) { sink += 1 }
      if lexicon.isEnglishWord(en) { sink += 1 }
      if lexicon.isKnownEnglish(en) { sink += 1 }
      if lexicon.isRealSyllable(vn) { sink += 1 }
      sink += auto.phraseFrequency(ph)
      if auto.isPhrasePrefix([ph[0]]) { sink += 1 }
    }
    let elapsedUs = Double(DispatchTime.now().uptimeNanoseconds - start) / Double(rounds) / 1e3
    XCTAssertGreaterThan(sink, 0)
    print(String(format: "[bench] dictionary hotLookups %.2f µs / vòng (6 lần tra)", elapsedUs))
    XCTAssertLessThan(elapsedUs, 150.0, "đường nóng tra từ điển quá chậm (Debug)")
  }

  /// Đo dựng nguội bảng gập dấu `SuggestionService` (toàn bộ từ điển VN → bảng tra `uniqueFoldedMatch`).
  func test_benchmark_suggestionService_warmUp() {
    let service = SuggestionService(lexiconManager: .shared)
    let start = DispatchTime.now().uptimeNanoseconds
    service.warmUp()
    let elapsedMs = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
    XCTAssertEqual(service.uniqueFoldedMatch(for: "buyt"), "buýt")
    print(String(format: "[bench] suggestionService warmUp %.1f ms", elapsedMs))
    XCTAssertLessThan(elapsedMs, 80.0, "dựng bảng gập dấu SuggestionService quá chậm (Debug)")
  }

  /// Đo dựng chỉ mục `PersonalUsage` (2.000 cụm) — chạy định kỳ ở nền trên `UsageStatistics`.
  func test_benchmark_personalUsage_rebuild() {
    let words = ["thành", "phố", "học", "sinh", "giỏi", "công", "nghệ", "thông", "tin", "việt",
                 "nam", "kiểm", "toán", "nhà", "nước", "hệ", "thống", "dữ", "liệu", "an",
                 "ninh", "mạng", "giao", "phần", "mềm", "máy", "tính", "điện", "tử", "khoa",
                 "kỹ", "thuật", "quản", "lý", "tài", "chính", "ngân", "sách", "đầu", "tư",
                 "phát", "triển", "kinh", "tế", "xã", "hội", "giáo", "dục", "y", "làm"]
    var phrases: [String: Int] = [:]
    phrases.reserveCapacity(2000)
    for i in 0..<2000 {
      let a = words[i % words.count]
      let b = words[(i / words.count + i * 7) % words.count]
      phrases["\(a) \(b)"] = (i % 8) + 1
    }
    let start = DispatchTime.now().uptimeNanoseconds
    let usage = PersonalUsage(words: ["thành": 10, "phố": 10], phrases: phrases)
    let elapsedMs = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
    XCTAssertGreaterThan(usage.phraseCount(["thành", "thành"]), 0)
    print(String(format: "[bench] personalUsage rebuild %.1f ms (%d phrases)", elapsedMs, phrases.count))
    XCTAssertLessThan(elapsedMs, 100.0, "dựng PersonalUsage quá chậm (Debug)")
  }
}
