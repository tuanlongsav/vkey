//
//  CompactPhraseTable.swift
//  VKeyPhraseTable
//
//  Bảng cụm 2–4 âm tiết + tiền tố của chúng cho `AutocorrectDictionary`, thay cho
//  `[String: Int]` + `Set<String>` (GĐ6, 12/2026). Đo trên 77.534 dòng của
//  `autocorrect-phrases.txt`: hai bảng băm Swift chiếm ~6,1 MB heap (mỗi khoá > 15 byte một
//  khối malloc riêng, cộng ô băm 16–24 byte ở hệ số tải ≤ 0,75); bảng này ~2,5 MB trong 7 khối
//  malloc. Bảng số đo: `Tools/probe/README.md`, mục "GĐ6".
//
//  Cấu trúc (mảng C do `Builder` cấp, hoặc vùng `mmap` của tệp dựng sẵn; `Storage` giải phóng):
//  - `blob`: byte UTF-8 của mọi khoá cụm (đã chuẩn hoá, `VietnameseSyllableKey`), nối liền nhau
//    theo thứ tự gặp trong tệp; cụm `i` là `blob[starts[i] ..< starts[i + 1]]`.
//  - `values[i]`: tần suất của cụm `i` (trùng khoá → giữ giá trị lớn hơn, như bản `Dictionary`;
//    giá trị vượt `UInt32.max` bị chặn trần — tệp thật ≤ 1.000).
//  - Tiền tố (1…n−1 âm tiết đầu) KHÔNG chép chuỗi: là đoạn đầu của chính một cụm trong `blob`,
//    lưu `(offset, độ dài)`.
//  - Hai bảng băm địa chỉ mở, dò tuyến tính, ô `UInt32` (0 = trống, còn lại = chỉ số + 1), băm
//    8 byte một lần trên byte khoá (`hashBytes`), hệ số tải ≤ 0,6.
//
//  Tốc độ (A/B cùng tiến trình, `MemoryFootprintMeasurementTests.testPhraseTableSpeedAB`): gói này
//  luôn biên dịch `-O` (xem `Package.swift`), nên kể cả ở Debug một lần tra ~56 ns (bảng cũ ~75 ns)
//  và dựng từ `.txt` ~15 ms (cũ ~30 ms). Biên dịch `-Onone` thì mã con trỏ viết tay chậm hơn
//  `Dictionary` (thư viện chuẩn vốn đã tối ưu) ~45% — lý do tách gói.
//
//  So khớp bằng byte thay vì phép bằng của `String` (tương đương chính tắc): mọi khoá ở cả hai
//  phía đều do `VietnameseSyllableKey.lookupKey` sinh ra — `canonicalKey` (ASCII) hoặc
//  `"\0" + NFC` — nên hai khoá tương đương chính tắc khi và chỉ khi trùng byte.
//  `CompactPhraseTableTests` đối chiếu từng khoá với bản `Dictionary`/`Set` cũ.
//
//  Định dạng tệp dựng sẵn (`mmap`): `CompactPhraseTable+Binary.swift`.
//  Bộ dựng tăng dần (`Builder`): `CompactPhraseTable+Builder.swift`.
//

import Darwin
import Foundation

public struct CompactPhraseTable: Sendable {
  let storage: Storage

  init(storage: Storage) { self.storage = storage }

  public static let empty = Builder(expectedPhrases: 0).build()

  /// Số cụm (khoá khác nhau).
  public var phraseCount: Int { storage.values.count }
  /// Số tiền tố khác nhau.
  public var prefixCount: Int { storage.prefixOffsets.count }
  public var isEmpty: Bool { storage.values.count == 0 }

  /// Bảng đọc từ tệp ánh xạ (`mmap`) thay vì dựng trên heap.
  public var isMapped: Bool { storage.isMapped }

  /// Byte của các mảng (không gồm phần dư của malloc).
  public var storageBytes: Int {
    let s = storage
    return s.blob.count + 4 * (s.starts.count + s.values.count + s.phraseSlots.count
      + s.prefixOffsets.count + s.prefixLengths.count + s.prefixSlots.count)
  }

  // MARK: - Tra

  /// Tần suất của cụm có khoá `key` (đã chuẩn hoá); `nil` khi không có.
  public func value(forKey key: String) -> Int? {
    var key = key
    return key.withUTF8 { value(forUTF8: $0) }
  }

  /// Overload nhận trực tiếp buffer byte UTF-8 (tránh malloc `String` > 15 byte trên đường nóng).
  public func value(forUTF8 k: UnsafeBufferPointer<UInt8>) -> Int? {
    let s = storage
    // Mảng rỗng có `ptr == nil` (vd tệp không có cụm hợp lệ: ô băm đã cấp, còn mảng thu về 0).
    guard let slots = s.phraseSlots.ptr, let starts = s.starts.ptr, let values = s.values.ptr else { return nil }
    let blob = s.blob.ptr
    let h = hashBytes(k.baseAddress, k.count)
    guard let i = probeSlot(
      slots: slots, slotCount: s.phraseSlots.count, hash: h,
      matches: { idx in
        let start = Int(starts[idx])
        return bytesEqual(blob, start, Int(starts[idx &+ 1]) &- start, k)
      })
    else { return nil }
    return Int(values[i])
  }

  /// `key` (đã chuẩn hoá) là tiền tố thực sự của ít nhất một cụm.
  public func containsPrefix(_ key: String) -> Bool {
    var key = key
    return key.withUTF8 { containsPrefix(utf8: $0) }
  }

  /// Overload nhận trực tiếp buffer byte UTF-8.
  public func containsPrefix(utf8 k: UnsafeBufferPointer<UInt8>) -> Bool {
    let s = storage
    guard let slots = s.prefixSlots.ptr, let offsets = s.prefixOffsets.ptr, let lengths = s.prefixLengths.ptr
    else { return false }
    let blob = s.blob.ptr
    let h = hashBytes(k.baseAddress, k.count)
    return probeSlot(
      slots: slots, slotCount: s.prefixSlots.count, hash: h,
      matches: { idx in bytesEqual(blob, Int(offsets[idx]), Int(lengths[idx]), k) }
    ) != nil
  }

  // MARK: - Lưu trữ

  /// Mảng C (malloc / realloc) cho kiểu số nguyên trơn; không tự giải phóng.
  struct RawArray<T> {
    var ptr: UnsafeMutablePointer<T>?
    var count = 0
    var capacity = 0

    mutating func reserve(_ n: Int) {
      if n > capacity { resize(to: n) }
    }

    mutating func resize(to n: Int) {
      guard n > 0 else {
        free(ptr)
        ptr = nil
        capacity = 0
        count = 0
        return
      }
      guard let raw = realloc(ptr, n * MemoryLayout<T>.stride) else {
        fatalError("CompactPhraseTable: hết bộ nhớ")
      }
      ptr = raw.assumingMemoryBound(to: T.self)
      capacity = n
    }

    @inline(__always)
    mutating func append(_ v: T) {
      if count == capacity { resize(to: Swift.max(16, capacity &* 2)) }
      ptr![count] = v
      count &+= 1
    }

    mutating func shrinkToFit() {
      if capacity != count { resize(to: count) }
    }

    /// Mảng `n` phần tử toàn 0 (calloc).
    static func zeroed(_ n: Int) -> RawArray {
      guard n > 0, let raw = calloc(n, MemoryLayout<T>.stride) else { return RawArray() }
      return RawArray(ptr: raw.assumingMemoryBound(to: T.self), count: n, capacity: n)
    }

    func deallocate() { free(ptr) }
  }

  /// Mảng chỉ đọc; mảng rỗng luôn có `ptr == nil` (tra dựa vào đó để khỏi chia cho ô băm 0).
  struct View<T> {
    let ptr: UnsafePointer<T>?
    let count: Int

    init(_ ptr: UnsafePointer<T>?, _ count: Int) {
      self.ptr = count > 0 ? ptr : nil
      self.count = count > 0 ? count : 0
    }

    init(_ a: RawArray<T>) { self.init(a.ptr.map { UnsafePointer($0) }, a.count) }

    var buffer: UnsafeBufferPointer<T> { UnsafeBufferPointer(start: ptr, count: count) }
  }

  /// Sở hữu bộ nhớ của bảng (bất biến sau khi dựng): các khối malloc của `Builder`, hoặc
  /// vùng `mmap` của tệp dựng sẵn.
  final class Storage: @unchecked Sendable {
    enum Owner {
      case heap([UnsafeMutableRawPointer])
      case mapped(UnsafeMutableRawPointer, Int)
    }

    let blob: View<UInt8>
    /// `phraseCount + 1` phần tử; phần tử cuối = `blob.count`.
    let starts: View<UInt32>
    let values: View<UInt32>
    let phraseSlots: View<UInt32>
    let prefixOffsets: View<UInt32>
    let prefixLengths: View<UInt32>
    let prefixSlots: View<UInt32>
    private let owner: Owner

    var isMapped: Bool {
      if case .mapped = owner { return true }
      return false
    }

    init(
      blob: View<UInt8>, starts: View<UInt32>, values: View<UInt32>,
      phraseSlots: View<UInt32>, prefixOffsets: View<UInt32>,
      prefixLengths: View<UInt32>, prefixSlots: View<UInt32>, owner: Owner
    ) {
      self.blob = blob
      self.starts = starts
      self.values = values
      self.phraseSlots = phraseSlots
      self.prefixOffsets = prefixOffsets
      self.prefixLengths = prefixLengths
      self.prefixSlots = prefixSlots
      self.owner = owner
    }

    deinit {
      switch owner {
      case .heap(let blocks): for b in blocks { free(b) }
      case .mapped(let base, let size): munmap(base, size)
      }
    }
  }
}

/// Dò tuyến tính trên bảng băm địa chỉ mở (0 = trống, còn lại = chỉ số + 1).
@inline(__always)
func probeSlot(
  slots: UnsafePointer<UInt32>,
  slotCount: Int,
  hash: UInt64,
  matches: (Int) -> Bool
) -> Int? {
  let mask = slotCount &- 1
  var pos = Int(truncatingIfNeeded: hash) & mask
  while true {
    let v = slots[pos]
    if v == 0 { return nil }
    let i = Int(v &- 1)
    if matches(i) { return i }
    pos = (pos &+ 1) & mask
  }
}
