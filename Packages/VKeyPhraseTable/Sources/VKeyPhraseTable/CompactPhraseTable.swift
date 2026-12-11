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
//  Tệp dựng sẵn `autocorrect-phrases.bin` (`serialized(sourceBytes:sourceSHA256:)`, đọc bằng
//  `init?(mappingFile:expectedSourceBytes:)`): chính các mảng trên, ánh xạ thẳng vào bộ nhớ
//  (`mmap`, chỉ đọc) — khỏi dựng lúc mở app, và trang sạch của tệp không tính vào footprint.
//  Bố cục (little-endian, mọi mảng `UInt32` thẳng hàng 4 byte):
//    0 magic "VKPHRTBL" · 8 `formatVersion` · 12 số cụm · 16 số byte tệp `.txt` nguồn ·
//    24 SHA-256 của tệp `.txt` (32 byte) · 56 số byte blob · 60 số ô băm cụm · 64 số tiền tố ·
//    68 số ô băm tiền tố · 72 `starts` (số cụm + 1) · `values` · ô băm cụm · offset tiền tố ·
//    độ dài tiền tố · ô băm tiền tố · blob.
//  Đổi `hashBytes` hay bố cục thì tăng `formatVersion`; đổi `.txt` hay cách chuẩn hoá khoá thì
//  sinh lại tệp (`CompactPhraseTableTests.testBundledBinaryMatchesText`, xem
//  `AutocorrectDictionary`; test đó hỏng khi tệp cũ).
//
//  So khớp bằng byte thay vì phép bằng của `String` (tương đương chính tắc): mọi khoá ở cả hai
//  phía đều do `VietnameseSyllableKey.lookupKey` sinh ra — `canonicalKey` (ASCII) hoặc
//  `"\0" + NFC` — nên hai khoá tương đương chính tắc khi và chỉ khi trùng byte.
//  `CompactPhraseTableTests` đối chiếu từng khoá với bản `Dictionary`/`Set` cũ.
//

import Darwin
import Foundation

public struct CompactPhraseTable: Sendable {
  private let storage: Storage

  private init(storage: Storage) { self.storage = storage }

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
    let s = storage
    // Mảng rỗng có `ptr == nil` (vd tệp không có cụm hợp lệ: ô băm đã cấp, còn mảng thu về 0).
    guard let slots = s.phraseSlots.ptr, let starts = s.starts.ptr, let values = s.values.ptr else { return nil }
    var key = key
    return key.withUTF8 { k -> Int? in
      let blob = s.blob.ptr
      let mask = s.phraseSlots.count &- 1
      var pos = Int(truncatingIfNeeded: hashBytes(k.baseAddress, k.count)) & mask
      while true {
        let v = slots[pos]
        if v == 0 { return nil }
        let i = Int(v &- 1)
        let start = Int(starts[i])
        if bytesEqual(blob, start, Int(starts[i &+ 1]) &- start, k) {
          return Int(values[i])
        }
        pos = (pos &+ 1) & mask
      }
    }
  }

  /// `key` (đã chuẩn hoá) là tiền tố thực sự của ít nhất một cụm.
  public func containsPrefix(_ key: String) -> Bool {
    let s = storage
    guard let slots = s.prefixSlots.ptr, let offsets = s.prefixOffsets.ptr, let lengths = s.prefixLengths.ptr
    else { return false }
    var key = key
    return key.withUTF8 { k -> Bool in
      let blob = s.blob.ptr
      let mask = s.prefixSlots.count &- 1
      var pos = Int(truncatingIfNeeded: hashBytes(k.baseAddress, k.count)) & mask
      while true {
        let v = slots[pos]
        if v == 0 { return false }
        let i = Int(v &- 1)
        if bytesEqual(blob, Int(offsets[i]), Int(lengths[i]), k) { return true }
        pos = (pos &+ 1) & mask
      }
    }
  }

  // MARK: - Lưu trữ

  /// Mảng C (malloc / realloc) cho kiểu số nguyên trơn; không tự giải phóng.
  fileprivate struct RawArray<T> {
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
  fileprivate struct View<T> {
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
  private final class Storage: @unchecked Sendable {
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

  // MARK: - Tệp dựng sẵn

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
    self.storage = storage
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
      let p = (base + offset).bindMemory(to: UInt32.self, capacity: Swift.max(n, 1))
      offset &+= 4 &* n
      return View(UnsafePointer(p), n)
    }
    let starts = take(phraseCount &+ 1)
    let values = take(phraseCount)
    let phraseSlots = take(phraseSlotCount)
    let prefixOffsets = take(prefixCount)
    let prefixLengths = take(prefixCount)
    let prefixSlots = take(prefixSlotCount)
    let blob = View(UnsafePointer((base + offset).bindMemory(to: UInt8.self, capacity: Swift.max(blobBytes, 1))), blobBytes)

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

  // MARK: - Dựng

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

    public mutating func beginPhrase() {
      phraseStart = blob.count
      wordEnds.count = 0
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
    }

    /// Ghi cụm vừa dựng; khoá đã có → giữ giá trị lớn hơn và bỏ phần byte vừa thêm
    /// (tiền tố của nó đã có từ lần gặp trước).
    public mutating func commitPhrase(value: Int) {
      let length = blob.count &- phraseStart
      let stored = UInt32(clamping: value)
      let keyStart = blob.ptr.map { UnsafePointer($0 + phraseStart) }
      let h = hashBytes(keyStart, length)

      if let slots = phraseSlots.ptr {
        let key = UnsafeBufferPointer(start: keyStart, count: length)
        let mask = phraseSlots.count &- 1
        var pos = Int(truncatingIfNeeded: h) & mask
        while true {
          let v = slots[pos]
          if v == 0 { break }
          let i = Int(v &- 1)
          let start = Int(starts.ptr![i])
          let end = i &+ 1 < values.count ? Int(starts.ptr![i &+ 1]) : phraseStart
          if bytesEqual(blob.ptr, start, end &- start, key) {
            if stored > values.ptr![i] { values.ptr![i] = stored }
            blob.count = phraseStart
            return
          }
          pos = (pos &+ 1) & mask
        }
      }

      starts.append(UInt32(phraseStart))
      values.append(stored)
      if values.count &* 5 > phraseSlots.count &* 3 {
        rehashPhrases(slotCount: Swift.max(16, phraseSlots.count &* 2))  // gồm cả cụm vừa thêm
      } else {
        Self.place(UInt32(values.count), hash: h, in: phraseSlots)
      }
      // Tệp cụm sắp theo vần, nên cụm liền nhau thường chung tiền tố: tiền tố trùng byte với
      // tiền tố cùng cấp của cụm vừa ghi trước đó thì đã có trong bảng — khỏi băm và dò.
      let ends = wordEnds.ptr!
      for w in 0 ..< wordEnds.count {
        let len = ends[w]
        if w < lastPrefixCount, lastPrefixLengths.ptr![w] == len,
           memcmp(blob.ptr! + Int(lastPrefixOffsets.ptr![w]), blob.ptr! + phraseStart, len) == 0 {
          continue
        }
        insertPrefixIfMissing(offset: phraseStart, length: len)
      }
      // Ghi nhớ tiền tố của cụm này cho cụm kế (byte của nó còn nguyên trong `blob`).
      for w in 0 ..< wordEnds.count {
        lastPrefixOffsets.ptr![w] = UInt32(phraseStart)
        lastPrefixLengths.ptr![w] = ends[w]
      }
      lastPrefixCount = wordEnds.count
    }

    private mutating func rehashPhrases(slotCount: Int) {
      phraseSlots.deallocate()
      phraseSlots = .zeroed(slotCount)
      for i in 0 ..< values.count {
        let start = Int(starts.ptr![i])
        let end = i &+ 1 < values.count ? Int(starts.ptr![i &+ 1]) : blob.count
        Self.place(UInt32(i &+ 1), hash: hashBytes(UnsafePointer(blob.ptr! + start), end &- start), in: phraseSlots)
      }
    }

    private mutating func insertPrefixIfMissing(offset: Int, length: Int) {
      let keyStart = UnsafePointer(blob.ptr! + offset)
      let h = hashBytes(keyStart, length)
      if let slots = prefixSlots.ptr {
        let key = UnsafeBufferPointer(start: keyStart, count: length)
        let mask = prefixSlots.count &- 1
        var pos = Int(truncatingIfNeeded: h) & mask
        while true {
          let v = slots[pos]
          if v == 0 { break }
          let i = Int(v &- 1)
          if bytesEqual(blob.ptr, Int(prefixOffsets.ptr![i]), Int(prefixLengths.ptr![i]), key) { return }
          pos = (pos &+ 1) & mask
        }
      }
      prefixOffsets.append(UInt32(offset))
      prefixLengths.append(UInt32(length))
      if prefixOffsets.count &* 5 > prefixSlots.count &* 3 {
        let newCount = Swift.max(16, prefixSlots.count &* 2)
        prefixSlots.deallocate()
        prefixSlots = .zeroed(newCount)
        for i in 0 ..< prefixOffsets.count {
          let hh = hashBytes(UnsafePointer(blob.ptr! + Int(prefixOffsets.ptr![i])), Int(prefixLengths.ptr![i]))
          Self.place(UInt32(i &+ 1), hash: hh, in: prefixSlots)
        }
      } else {
        Self.place(UInt32(prefixOffsets.count), hash: h, in: prefixSlots)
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

// MARK: - Hàm byte

/// Băm byte khoá: đọc 8 byte một lần (đuôi đọc chồng lấn, không đọc ra ngoài khoá) rồi trộn
/// kiểu splitmix64. Ít lời gọi hơn hẳn băm từng byte — bản Debug không inline truy cập con trỏ.
/// Độ dài được trộn vào hạt giống nên các đoạn đọc chồng lấn không gây trùng giữa độ dài khác nhau.
@inline(__always)
private func hashBytes(_ p: UnsafePointer<UInt8>?, _ n: Int) -> UInt64 {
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
private func bytesEqual(
  _ blob: UnsafePointer<UInt8>?, _ start: Int, _ length: Int, _ key: UnsafeBufferPointer<UInt8>
) -> Bool {
  guard length == key.count else { return false }
  guard length > 0 else { return true }
  return memcmp(blob! + start, key.baseAddress!, length) == 0
}
