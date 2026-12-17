//
//  CompactPhraseTable+Binary.swift
//  VKeyPhraseTable
//
//  Định dạng tệp dựng sẵn `autocorrect-phrases.bin` (ghi tuần tự, ánh xạ `mmap`,
//  kiểm toàn vẹn biên) và hàm băm / so khớp byte.
//
//  Bố cục (little-endian, mọi mảng `UInt32` thẳng hàng 4 byte):
//    0 magic "VKPHRTBL" · 8 `formatVersion` · 12 số cụm · 16 số byte tệp `.txt` nguồn ·
//    24 SHA-256 của tệp `.txt` (32 byte) · 56 số byte blob · 60 số ô băm cụm · 64 số tiền tố ·
//    68 số ô băm tiền tố · 72 `starts` (số cụm + 1) · `values` · ô băm cụm · offset tiền tố ·
//    độ dài tiền tố · ô băm tiền tố · blob.
//  Đổi `hashBytes` hay bố cục thì tăng `formatVersion`; đổi `.txt` hay cách chuẩn hoá khoá thì
//  sinh lại tệp (`CompactPhraseTableTests.testBundledBinaryMatchesText`, xem
//  `AutocorrectDictionary`; test đó hỏng khi tệp cũ).
//

import Darwin
import Foundation

extension CompactPhraseTable {
  /// Tăng khi đổi bố cục tệp, `hashBytes` hoặc cách chuẩn hoá khoá.
  public static let formatVersion: UInt32 = 1
  private static let magic: UInt64 = 0x4C42_5452_4850_4B56  // "VKPHRTBL" little-endian
  private static let headerSize = 72

  /// Ảnh tệp `autocorrect-phrases.bin` của bảng này. `sourceBytes` / `sourceSHA256`: kích thước
  /// và SHA-256 (32 byte) của tệp `.txt` đã dựng ra bảng — lúc chạy so kích thước để bỏ tệp cũ,
  /// `Tools/release_build.sh` so SHA-256.
  public func serialized(sourceBytes: Int, sourceSHA256: [UInt8]) -> Data {
    precondition(sourceSHA256.count == 32, "SHA-256 phải 32 byte")
    let s = storage
    var out = Data()
    out.reserveCapacity(Self.headerSize + storageBytes)
    func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { out.append(contentsOf: $0) } }
    func put<T>(_ v: View<T>) { if let p = v.ptr { out.append(UnsafeBufferPointer(start: p, count: v.count)) } }
    put(Self.magic)
    put(Self.formatVersion)
    put(UInt32(s.values.count))
    put(UInt64(sourceBytes))
    out.append(contentsOf: sourceSHA256)
    put(UInt32(s.blob.count))
    put(UInt32(s.phraseSlots.count))
    put(UInt32(s.prefixOffsets.count))
    put(UInt32(s.prefixSlots.count))
    assert(out.count == Self.headerSize)
    // `starts` luôn có phần tử chốt (= số byte blob), kể cả khi không có cụm nào.
    if s.starts.count == s.values.count &+ 1 { put(s.starts) } else { put(UInt32(s.blob.count)) }
    put(s.values)
    put(s.phraseSlots)
    put(s.prefixOffsets)
    put(s.prefixLengths)
    put(s.prefixSlots)
    put(s.blob)
    return out
  }

  /// Ánh xạ tệp dựng sẵn (chỉ đọc). `nil` khi thiếu tệp, sai magic / phiên bản, sai kích thước,
  /// lệch `expectedSourceBytes` (tệp `.txt` đã đổi mà chưa sinh lại `.bin`) hoặc có chỉ số
  /// vượt mảng — khi đó người gọi dựng lại từ `.txt`.
  public init?(mappingFile url: URL, expectedSourceBytes: Int?) {
    let fd = open(url.path, O_RDONLY | O_CLOEXEC)
    guard fd >= 0 else { return nil }
    defer { close(fd) }
    var st = stat()
    guard fstat(fd, &st) == 0, st.st_size >= Self.headerSize, st.st_size <= Int(UInt32.max) else { return nil }
    let size = Int(st.st_size)
    guard let base = mmap(nil, size, PROT_READ, MAP_PRIVATE, fd, 0), base != MAP_FAILED else { return nil }
    guard let storage = Self.validatedStorage(base: base, size: size, expectedSourceBytes: expectedSourceBytes) else {
      munmap(base, size)
      return nil
    }
    self.init(storage: storage)
  }

  private static func validatedStorage(
    base: UnsafeMutableRawPointer, size: Int, expectedSourceBytes: Int?
  ) -> Storage? {
    let raw = UnsafeRawPointer(base)
    func u32(_ o: Int) -> Int { Int(UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: o, as: UInt32.self))) }
    func u64(_ o: Int) -> UInt64 { UInt64(littleEndian: raw.loadUnaligned(fromByteOffset: o, as: UInt64.self)) }
    guard u64(0) == magic, u32(8) == Int(formatVersion) else { return nil }
    let phraseCount = u32(12)
    if let expectedSourceBytes, u64(16) != UInt64(expectedSourceBytes) { return nil }
    let blobBytes = u32(56)
    let phraseSlotCount = u32(60)
    let prefixCount = u32(64)
    let prefixSlotCount = u32(68)
    // Ô băm: 0 hoặc luỹ thừa 2 và luôn còn ô trống (dò tuyến tính phải dừng).
    func slotsOK(_ slots: Int, _ entries: Int) -> Bool {
      slots == 0 ? entries == 0 : (slots & (slots &- 1)) == 0 && slots > entries
    }
    guard slotsOK(phraseSlotCount, phraseCount), slotsOK(prefixSlotCount, prefixCount) else { return nil }
    let words = (phraseCount &+ 1) &+ phraseCount &+ phraseSlotCount &+ 2 &* prefixCount &+ prefixSlotCount
    guard headerSize &+ 4 &* words &+ blobBytes == size else { return nil }

    var offset = headerSize
    func take(_ n: Int) -> View<UInt32> {
      guard n > 0 else { return View(nil, 0) }
      let p = (base + offset).bindMemory(to: UInt32.self, capacity: n)
      offset &+= 4 &* n
      return View(UnsafePointer(p), n)
    }
    let starts = take(phraseCount &+ 1)
    let values = take(phraseCount)
    let phraseSlots = take(phraseSlotCount)
    let prefixOffsets = take(prefixCount)
    let prefixLengths = take(prefixCount)
    let prefixSlots = take(prefixSlotCount)
    let blob: View<UInt8> = blobBytes > 0
      ? View(UnsafePointer((base + offset).bindMemory(to: UInt8.self, capacity: blobBytes)), blobBytes)
      : View(nil, 0)

    // Mọi chỉ số trong biên: tệp hỏng thì dựng lại từ `.txt`, không đọc ra ngoài vùng ánh xạ.
    var previous = 0
    for v in starts.buffer {
      let x = Int(v)
      if x < previous || x > blobBytes { return nil }
      previous = x
    }
    guard previous == blobBytes else { return nil }
    // Mỗi ô khác 0 trỏ vào một mục có thật, và số ô khác 0 đúng bằng số mục: cùng với
    // `slots > entries` ở trên, bảng luôn còn ô trống nên vòng dò khi tra khoá vắng mặt dừng.
    func slotsValid(_ slots: View<UInt32>, _ entries: Int) -> Bool {
      var used = 0
      for v in slots.buffer where v != 0 {
        if Int(v) > entries { return false }
        used &+= 1
      }
      return used == entries
    }
    guard slotsValid(phraseSlots, phraseCount), slotsValid(prefixSlots, prefixCount) else { return nil }
    if let offs = prefixOffsets.ptr, let lens = prefixLengths.ptr {
      for i in 0 ..< prefixCount where Int(offs[i]) &+ Int(lens[i]) > blobBytes { return nil }
    }
    // Đọc trước ở nền: lần tra đầu trên đường gõ phím khỏi chờ đọc đĩa.
    madvise(base, size, MADV_WILLNEED)
    return Storage(
      blob: blob, starts: starts, values: values, phraseSlots: phraseSlots,
      prefixOffsets: prefixOffsets, prefixLengths: prefixLengths, prefixSlots: prefixSlots,
      owner: .mapped(base, size))
  }
}

// MARK: - Hàm byte

/// Băm byte khoá: đọc 8 byte một lần (đuôi đọc chồng lấn, không đọc ra ngoài khoá) rồi trộn
/// kiểu splitmix64. Ít lời gọi hơn hẳn băm từng byte — bản Debug không inline truy cập con trỏ.
/// Độ dài được trộn vào hạt giống nên các đoạn đọc chồng lấn không gây trùng giữa độ dài khác nhau.
@inline(__always)
func hashBytes(_ p: UnsafePointer<UInt8>?, _ n: Int) -> UInt64 {
  var h: UInt64 = 0x9E37_79B9_7F4A_7C15 ^ UInt64(truncatingIfNeeded: n) &* 0xD6E8_FEB8_6659_FD93
  guard n > 0, let p else { return mix64(h) }
  let raw = UnsafeRawPointer(p)
  if n >= 8 {
    var i = 0
    while i &+ 8 <= n {
      h = mix64(h ^ raw.loadUnaligned(fromByteOffset: i, as: UInt64.self))
      i &+= 8
    }
    if i < n { h = mix64(h ^ raw.loadUnaligned(fromByteOffset: n &- 8, as: UInt64.self)) }
  } else if n >= 4 {
    let a = UInt64(raw.loadUnaligned(fromByteOffset: 0, as: UInt32.self))
    let b = UInt64(raw.loadUnaligned(fromByteOffset: n &- 4, as: UInt32.self))
    h = mix64(h ^ (a | b << 32))
  } else {
    var t: UInt64 = 0
    var i = 0
    while i < n {
      t = t << 8 | UInt64(p[i])
      i &+= 1
    }
    h = mix64(h ^ t)
  }
  return h
}

@inline(__always)
private func mix64(_ x: UInt64) -> UInt64 {
  var z = x &* 0xBF58_476D_1CE4_E5B9
  z = (z ^ (z >> 31)) &* 0x94D0_49BB_1331_11EB
  return z ^ (z >> 29)
}

@inline(__always)
func bytesEqual(
  _ blob: UnsafePointer<UInt8>?, _ start: Int, _ length: Int, _ key: UnsafeBufferPointer<UInt8>
) -> Bool {
  guard length == key.count else { return false }
  guard length > 0 else { return true }
  return memcmp(blob! + start, key.baseAddress!, length) == 0
}
