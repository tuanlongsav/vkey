//
//  CompactPhraseTable+Builder.swift
//  VKeyPhraseTable
//
//  Bộ dựng tăng dần `CompactPhraseTable.Builder` (`~Copyable`) khi quét tệp cụm.
//

import Darwin
import Foundation

extension CompactPhraseTable {
  /// Dựng tăng dần khi quét tệp cụm. Mỗi cụm: `beginPhrase()`, `appendWord(_:)` từng âm tiết
  /// (đã chuẩn hoá, khác rỗng), rồi `commitPhrase(value:)` hoặc `discardPhrase()`; cuối cùng
  /// `build()` (tiêu thụ bộ dựng; bỏ dở thì `deinit` giải phóng). Là struct `~Copyable` chứ
  /// không phải class: bản Debug kiểm exclusivity động ở mỗi lần đọc thuộc tính của class.
  public struct Builder: ~Copyable {
    private var blob = RawArray<UInt8>()
    private var starts = RawArray<UInt32>()
    private var values = RawArray<UInt32>()
    private var phraseSlots: RawArray<UInt32>
    private var prefixOffsets = RawArray<UInt32>()
    private var prefixLengths = RawArray<UInt32>()
    private var prefixSlots: RawArray<UInt32>
    /// Độ dài (tính từ đầu cụm đang dựng) sau mỗi âm tiết trừ âm tiết cuối.
    private var wordEnds = RawArray<Int>()
    /// Tiền tố từng cấp của cụm mới ghi gần nhất (offset trong `blob`, độ dài).
    private var lastPrefixOffsets = RawArray<UInt32>()
    private var lastPrefixLengths = RawArray<Int>()
    private var lastPrefixCount = 0
    private var phraseStart = 0
    private var inPhrase = false

    public init(expectedPhrases: Int, expectedBlobBytes: Int = 0) {
      phraseSlots = .zeroed(Self.slotCount(for: expectedPhrases))
      prefixSlots = .zeroed(Self.slotCount(for: expectedPhrases / 2))
      if expectedPhrases > 0 {
        starts.reserve(expectedPhrases + 1)
        values.reserve(expectedPhrases)
        prefixOffsets.reserve(expectedPhrases / 2)
        prefixLengths.reserve(expectedPhrases / 2)
      }
      if expectedBlobBytes > 0 { blob.reserve(expectedBlobBytes) }
      wordEnds.reserve(8)
      lastPrefixOffsets.reserve(8)
      lastPrefixLengths.reserve(8)
    }

    deinit {
      blob.deallocate()
      starts.deallocate()
      values.deallocate()
      phraseSlots.deallocate()
      prefixOffsets.deallocate()
      prefixLengths.deallocate()
      prefixSlots.deallocate()
      wordEnds.deallocate()
      lastPrefixOffsets.deallocate()
      lastPrefixLengths.deallocate()
    }

    /// Số ô (luỹ thừa 2) để `count` mục có hệ số tải ≤ 0,6; 0 khi `count == 0`.
    private static func slotCount(for count: Int) -> Int {
      guard count > 0 else { return 0 }
      var n = 16
      while n &* 3 < count &* 5 { n <<= 1 }
      return n
    }

    @inline(__always)
    private static func needsRehash(entries: Int, slotCount: Int) -> Bool {
      entries &* 5 > slotCount &* 3
    }

    public mutating func beginPhrase() {
      if inPhrase {
        blob.count = phraseStart
      }
      phraseStart = blob.count
      wordEnds.count = 0
      inPhrase = true
    }

    public mutating func appendWord(_ word: String) {
      if blob.count > phraseStart {
        wordEnds.append(blob.count &- phraseStart)
        if lastPrefixOffsets.capacity < wordEnds.count {
          lastPrefixOffsets.reserve(wordEnds.capacity)
          lastPrefixLengths.reserve(wordEnds.capacity)
        }
        blob.append(0x20)
      }
      var word = word
      word.withUTF8 { w in
        guard let src = w.baseAddress, w.count > 0 else { return }
        if blob.count &+ w.count > blob.capacity {
          blob.reserve(Swift.max(blob.count &+ w.count, blob.capacity &* 2))
        }
        (blob.ptr! + blob.count).update(from: src, count: w.count)
        blob.count &+= w.count
      }
    }

    public mutating func discardPhrase() {
      blob.count = phraseStart
      wordEnds.count = 0
      inPhrase = false
    }

    /// Ghi cụm vừa dựng; khoá đã có → giữ giá trị lớn hơn và bỏ phần byte vừa thêm
    /// (tiền tố của nó đã có từ lần gặp trước). Cụm rỗng (không có `appendWord`) bị bỏ qua an toàn.
    public mutating func commitPhrase(value: Int) {
      guard inPhrase else { return }
      inPhrase = false
      let length = blob.count &- phraseStart
      guard length > 0, let blobBase = blob.ptr else {
        blob.count = phraseStart
        return
      }
      let stored = UInt32(clamping: value)
      let keyStart = UnsafePointer(blobBase + phraseStart)
      let h = hashBytes(keyStart, length)

      if values.count > 0, let slots = phraseSlots.ptr, let startsPtr = starts.ptr {
        let key = UnsafeBufferPointer(start: keyStart, count: length)
        let count = values.count
        let startBoundary = phraseStart
        if let i = probeSlot(
          slots: UnsafePointer(slots), slotCount: phraseSlots.count, hash: h,
          matches: { idx in
            let start = Int(startsPtr[idx])
            let end = idx &+ 1 < count ? Int(startsPtr[idx &+ 1]) : startBoundary
            return bytesEqual(blobBase, start, end &- start, key)
          })
        {
          if stored > values.ptr![i] { values.ptr![i] = stored }
          blob.count = phraseStart
          return
        }
      }

      starts.append(UInt32(phraseStart))
      values.append(stored)
      if Self.needsRehash(entries: values.count, slotCount: phraseSlots.count) {
        let count = values.count
        let startsPtr = starts.ptr!
        let blobCount = blob.count
        Self.rehash(&phraseSlots, count: count) { i in
          let start = Int(startsPtr[i])
          let end = i &+ 1 < count ? Int(startsPtr[i &+ 1]) : blobCount
          return hashBytes(UnsafePointer(blobBase + start), end &- start)
        }
      } else {
        Self.place(UInt32(values.count), hash: h, in: phraseSlots)
      }
      // Tệp cụm sắp theo vần, nên cụm liền nhau thường chung tiền tố: tiền tố trùng byte với
      // tiền tố cùng cấp của cụm vừa ghi trước đó thì đã có trong bảng — khỏi băm và dò.
      if wordEnds.count > 0,
         let ends = wordEnds.ptr,
         let lastOffs = lastPrefixOffsets.ptr,
         let lastLens = lastPrefixLengths.ptr
      {
        for w in 0 ..< wordEnds.count {
          let len = ends[w]
          if w < lastPrefixCount, lastLens[w] == len,
             memcmp(blobBase + Int(lastOffs[w]), blobBase + phraseStart, len) == 0 {
            continue
          }
          insertPrefixIfMissing(offset: phraseStart, length: len)
        }
        // Ghi nhớ tiền tố của cụm này cho cụm kế (byte của nó còn nguyên trong `blob`).
        for w in 0 ..< wordEnds.count {
          lastOffs[w] = UInt32(phraseStart)
          lastLens[w] = ends[w]
        }
        lastPrefixCount = wordEnds.count
      } else {
        lastPrefixCount = 0
      }
    }

    private mutating func insertPrefixIfMissing(offset: Int, length: Int) {
      let keyStart = UnsafePointer(blob.ptr! + offset)
      let h = hashBytes(keyStart, length)
      if prefixOffsets.count > 0,
         let slots = prefixSlots.ptr,
         let offs = prefixOffsets.ptr,
         let lens = prefixLengths.ptr {
        let key = UnsafeBufferPointer(start: keyStart, count: length)
        let blobPtr = blob.ptr
        if probeSlot(
          slots: UnsafePointer(slots), slotCount: prefixSlots.count, hash: h,
          matches: { idx in bytesEqual(blobPtr, Int(offs[idx]), Int(lens[idx]), key) }
        ) != nil {
          return
        }
      }
      prefixOffsets.append(UInt32(offset))
      prefixLengths.append(UInt32(length))
      if Self.needsRehash(entries: prefixOffsets.count, slotCount: prefixSlots.count) {
        let blobPtr = blob.ptr!
        let offs = prefixOffsets.ptr!
        let lens = prefixLengths.ptr!
        Self.rehash(&prefixSlots, count: prefixOffsets.count) { i in
          hashBytes(UnsafePointer(blobPtr + Int(offs[i])), Int(lens[i]))
        }
      } else {
        Self.place(UInt32(prefixOffsets.count), hash: h, in: prefixSlots)
      }
    }

    @inline(__always)
    private static func rehash(
      _ slots: inout RawArray<UInt32>,
      count: Int,
      hashForIndex: (Int) -> UInt64
    ) {
      let newCount = Swift.max(16, slots.count &* 2)
      slots.deallocate()
      slots = .zeroed(newCount)
      for i in 0 ..< count {
        place(UInt32(i &+ 1), hash: hashForIndex(i), in: slots)
      }
    }

    @inline(__always)
    private static func place(_ entry: UInt32, hash: UInt64, in slots: RawArray<UInt32>) {
      let p = slots.ptr!
      let mask = slots.count &- 1
      var pos = Int(truncatingIfNeeded: hash) & mask
      while p[pos] != 0 { pos = (pos &+ 1) & mask }
      p[pos] = entry
    }

    /// Bảng bất biến; mảng thu gọn đúng kích thước. Gọi một lần.
    public consuming func build() -> CompactPhraseTable {
      // Nếu có cụm đang dựng dở chưa commit/discard thì cắt bỏ phần byte thừa trước khi chốt `starts`.
      if inPhrase {
        blob.count = phraseStart
        inPhrase = false
      }
      wordEnds.deallocate()
      lastPrefixOffsets.deallocate()
      lastPrefixLengths.deallocate()
      starts.append(UInt32(blob.count))
      blob.shrinkToFit()
      starts.shrinkToFit()
      values.shrinkToFit()
      prefixOffsets.shrinkToFit()
      prefixLengths.shrinkToFit()
      let blocks: [UnsafeMutableRawPointer] = [
        blob.ptr.map(UnsafeMutableRawPointer.init), starts.ptr.map(UnsafeMutableRawPointer.init),
        values.ptr.map(UnsafeMutableRawPointer.init), phraseSlots.ptr.map(UnsafeMutableRawPointer.init),
        prefixOffsets.ptr.map(UnsafeMutableRawPointer.init), prefixLengths.ptr.map(UnsafeMutableRawPointer.init),
        prefixSlots.ptr.map(UnsafeMutableRawPointer.init),
      ].compactMap { $0 }
      let table = CompactPhraseTable(storage: Storage(
        blob: View(blob), starts: View(starts), values: View(values), phraseSlots: View(phraseSlots),
        prefixOffsets: View(prefixOffsets), prefixLengths: View(prefixLengths), prefixSlots: View(prefixSlots),
        owner: .heap(blocks)))
      discard self  // bộ nhớ đã chuyển cho `Storage`, không chạy `deinit`
      return table
    }
  }
}
