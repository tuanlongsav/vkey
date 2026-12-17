//
//  LexiconManager.swift
//  vkey
//
//  Manages the embedded + remote-update lexicons and exposes thread-safe
//  lookups for the spell engine. Extracted from InputProcessor.swift in
//  1.5.0 (Phase 3 split).
//

import Defaults
import Foundation
import os
import VKeyCore

final class LexiconManager {
  static let shared = LexiconManager()

  /// Toàn bộ bảng từ điển đang hiệu lực gom vào một snapshot bất biến duy nhất:
  /// đọc trên đường nóng chỉ cần 1 khoá `OSAllocatedUnfairLock` cực ngắn rồi tra ngoài khoá,
  /// đồng thời luôn nhất quán giữa `vnLexicon`, `vnCanonicalKeys`, `enLexicon` và `baseSyllableIndex`.
  private final class Snapshot: @unchecked Sendable {
    let vnLexicon: InMemoryLexicon
    let enLexicon: InMemoryLexicon
    let keepLexicon: InMemoryLexicon
    /// Khoá chuẩn không phụ thuộc vị trí dấu thanh của `vnLexicon` — để người dùng đặt dấu
    /// kiểu cũ (`khỏe`, `hòa`, `thủy`) vẫn khớp khi offline (bản nhúng chỉ có kiểu mới).
    let vnCanonicalKeys: Set<String>
    /// Chỉ mục âm tiết thật của từ điển đang dùng (nhúng hoặc gói cập nhật, gồm cả
    /// danh sách giữ tiếng Việt). `.empty` tới khi `reload` dựng xong lần đầu.
    let baseSyllableIndex: SyllableIndex

    init(
      vnLexicon: InMemoryLexicon,
      enLexicon: InMemoryLexicon,
      keepLexicon: InMemoryLexicon,
      vnCanonicalKeys: Set<String>,
      baseSyllableIndex: SyllableIndex
    ) {
      self.vnLexicon = vnLexicon
      self.enLexicon = enLexicon
      self.keepLexicon = keepLexicon
      self.vnCanonicalKeys = vnCanonicalKeys
      self.baseSyllableIndex = baseSyllableIndex
    }
  }

  private let snapshotBox: LockedSnapshot<Snapshot>
  private var currentSnapshot: Snapshot { snapshotBox.value }
  /// Tuần tự hoá mọi lần `reload()` ở nền để bản nạp cũ không bao giờ ghi đè bản mới hơn.
  private let reloadQueue = DispatchQueue(
    label: "dev.longht.vkey.lexiconReload", qos: .userInitiated,
    autoreleaseFrequency: .workItem
  )

  private let updateClient: LexiconUpdateClient
  /// Chỉ đồng bộ `EnVnReference.shared` ở instance mặc định (`shared`), không để
  /// instance cục bộ (dùng `updatePackageURL` riêng trong test) ghi đè bảng toàn cục.
  private let updatesSharedBilingualReference: Bool

  /// Ba danh sách từ điển cá nhân, đã chuẩn hoá (`nfcDictionaryToken`).
  struct PersonalDictionary: Sendable {
    let allow: Set<String>
    let deny: Set<String>
    /// Khoá chuẩn các mục chặn một âm tiết (`khỏe` chặn luôn `khoẻ`).
    let denyCanonical: Set<String>
    let keep: Set<String>
    /// Âm tiết trong `allow` + `keep`: coi là âm tiết thật dù từ điển không có.
    var syllableIndex: SyllableIndex = .empty

    /// Kiểm tra `normalizedToken` (đã chuẩn hoá `nfcDictionaryToken`) có nằm trong
    /// `deny` hoặc `denyCanonical` (không phân biệt kiểu dấu cũ/mới) hay không.
    func isDenied(_ normalizedToken: String) -> Bool {
      if deny.contains(normalizedToken) { return true }
      if VietnameseText.hasDiacritic(normalizedToken),
         let key = VietnameseSyllableKey.canonicalKey(normalizedToken),
         denyCanonical.contains(key) {
        return true
      }
      return false
    }

    /// Kiểm tra `normalizedToken` là từ tiếng Việt có dấu được người dùng cho phép trong `allow`.
    func allowsVietnameseWithDiacritic(_ normalizedToken: String) -> Bool {
      allow.contains(normalizedToken) && VietnameseText.hasDiacritic(normalizedToken)
    }
  }

  /// Cờ `Defaults` đọc trên đường nóng mỗi phím (`isInstantRestoreEnglish`, `isRealSyllable`,
  /// `isVietnameseWord`, `isKnownEnglish`): cache bằng `DefaultsDerivedCache` để không gọi
  /// `CFPreferences` lặp hàng trăm lần mỗi từ / khi xếp hạng tự sửa.
  private static let personalDictionaryEnabledCache = DefaultsDerivedCache<Bool>(
    .personalDictionaryEnabled
  ) { Defaults[.personalDictionaryEnabled] }

  private static let useEnVnReferenceCache = DefaultsDerivedCache<Bool>(
    .useEnVnReference
  ) { Defaults[.useEnVnReference] }

  static var isPersonalDictionaryEnabled: Bool { personalDictionaryEnabledCache.value }
  static var isEnVnReferenceEnabled: Bool { useEnVnReferenceCache.value }

  /// Trước đây MỖI lần tra (`isVietnameseWord`, `shouldKeepVietnamese`,
  /// `isInstantRestoreEnglish`) đọc `[String]` từ Defaults, chuẩn hoá từng mục
  /// rồi dựng `Set` mới — `isInstantRestoreEnglish` chạy mỗi phím, còn
  /// `SpellDecisionEngine`/thống kê/đoán từ gọi `isVietnameseWord` nhiều lần mỗi
  /// từ. Giờ dựng một lần, dựng lại khi một trong ba danh sách đổi.
  private let personalDictionaryCache = DefaultsDerivedCache<PersonalDictionary>(
    .userAllowWords, .userDenyWords, .userKeepWords
  ) {
    let allow = Set(Defaults[.userAllowWords].map { $0.nfcDictionaryToken }.filter { !$0.isEmpty })
    let deny = Set(Defaults[.userDenyWords].map { $0.nfcDictionaryToken }.filter { !$0.isEmpty })
    let denyCanonical = Set(deny.compactMap { entry -> String? in
      guard !entry.contains(" ") else { return nil }
      return VietnameseSyllableKey.canonicalKey(entry)
    })
    let keep = Set(Defaults[.userKeepWords].map { $0.nfcDictionaryToken }.filter { !$0.isEmpty })
    return PersonalDictionary(
      allow: allow,
      deny: deny,
      denyCanonical: denyCanonical,
      keep: keep,
      syllableIndex: SyllableIndex(words: allow, extra: keep, denying: deny)
    )
  }

  private static func canonicalKeys(for words: Set<String>) -> Set<String> {
    var keys = Set<String>()
    keys.reserveCapacity(words.count)
    for w in words {
      if let k = VietnameseSyllableKey.canonicalKey(w) {
        keys.insert(k)
      }
    }
    return keys
  }

  private static func embeddedLexicons() -> (vn: InMemoryLexicon, en: InMemoryLexicon, keep: InMemoryLexicon) {
    func make(_ words: Set<String>) -> InMemoryLexicon {
      InMemoryLexicon(version: EmbeddedLexiconData.version, source: .embedded, words: words)
    }
    return (
      make(EmbeddedLexiconData.vietnameseWords),
      make(EmbeddedLexiconData.fallbackEnglishWords),
      make(EmbeddedLexiconData.keepVietnameseWords)
    )
  }

  init(updatePackageURL: URL? = nil) {
    // Khởi tạo nhẹ: chưa nạp `fallbackEnglishWords` (~10.9k từ) khi chưa biết có gói cập nhật
    // trên đĩa hay không — tránh đọc `english-common.txt` và giữ thừa trong RAM suốt phiên
    // nếu đã có `lexicon-update.json`.
    let initialVN = InMemoryLexicon(
      version: EmbeddedLexiconData.version,
      source: .embedded,
      words: EmbeddedLexiconData.vietnameseWords
    )
    let initialEN = InMemoryLexicon(
      version: EmbeddedLexiconData.version,
      source: .embedded,
      words: EmbeddedLexiconData.englishWords
    )
    let initialKeep = InMemoryLexicon(
      version: EmbeddedLexiconData.version,
      source: .embedded,
      words: EmbeddedLexiconData.keepVietnameseWords
    )
    // Trong test `reload()` chạy đồng bộ ngay bên dưới nên không dựng `vnCanonicalKeys` hai lần.
    let initialCanonical = RuntimeEnvironment.isRunningTests
      ? Set<String>()
      : Self.canonicalKeys(for: initialVN.words)
    self.snapshotBox = LockedSnapshot(
      Snapshot(
        vnLexicon: initialVN,
        enLexicon: initialEN,
        keepLexicon: initialKeep,
        vnCanonicalKeys: initialCanonical,
        baseSyllableIndex: .empty
      )
    )

    self.updatesSharedBilingualReference = (updatePackageURL == nil)
    self.updateClient = LexiconUpdateClient(updatePackageURL: updatePackageURL)

    reload()
  }

  func personalDictionary() -> PersonalDictionary {
    personalDictionaryCache.value
  }

  func reload() {
    reload(completion: nil)
  }

  func reload(completion: (() -> Void)?) {
    let performReload = { [weak self] in
      guard let self = self else { return }
      let trace = StartupTrace.begin("lexicon-reload")
      defer { StartupTrace.end(trace) }

      let selectedVN: InMemoryLexicon
      let selectedEN: InMemoryLexicon
      let selectedKeep: InMemoryLexicon

      // 1.5.0: also load the bilingual maps if the package carries them.
      var packageForBilingual: LexiconUpdatePackage?

      if let package = self.updateClient.loadSavedPackage(),
        package.version > EmbeddedLexiconData.version
      {
        var vnWords = Set<String>()
        vnWords.reserveCapacity(package.vietnamese.count)
        for word in package.vietnamese {
          let token = word.normalizedDictionaryToken
          if !token.isEmpty { vnWords.insert(token) }
        }

        var enWords = Set<String>()
        enWords.reserveCapacity(package.english.count + EmbeddedLexiconData.englishWords.count)
        for word in package.english {
          let token = word.normalizedDictionaryToken
          if !token.isEmpty { enWords.insert(token) }
        }
        enWords.formUnion(EmbeddedLexiconData.englishWords)

        var keepWords = Set<String>()
        keepWords.reserveCapacity(package.keep.count + EmbeddedLexiconData.keepVietnameseWords.count)
        for word in package.keep {
          let token = word.normalizedDictionaryToken
          if !token.isEmpty { keepWords.insert(token) }
        }
        keepWords.formUnion(EmbeddedLexiconData.keepVietnameseWords)

        selectedVN = InMemoryLexicon(version: package.version, source: .updatePackage, words: vnWords)
        selectedEN = InMemoryLexicon(version: package.version, source: .updatePackage, words: enWords)
        selectedKeep = InMemoryLexicon(version: package.version, source: .updatePackage, words: keepWords)
        packageForBilingual = package
      } else {
        // Chỉ đọc `english-common.txt` (`fallbackEnglishWords`) khi chạy offline / không có gói cập nhật.
        let (embeddedVN, embeddedEN, embeddedKeep) = Self.embeddedLexicons()
        selectedVN = embeddedVN
        selectedEN = embeddedEN
        selectedKeep = embeddedKeep
      }

      let syllableIndex = SyllableIndex(words: selectedVN.words, extra: selectedKeep.words)
      let prev = self.currentSnapshot
      let vnCanonical: Set<String> =
        if selectedVN.source == .embedded,
           prev.vnLexicon.source == .embedded,
           !prev.vnCanonicalKeys.isEmpty
        {
          prev.vnCanonicalKeys
        } else {
          Self.canonicalKeys(for: selectedVN.words)
        }
      let nextSnapshot = Snapshot(
        vnLexicon: selectedVN,
        enLexicon: selectedEN,
        keepLexicon: selectedKeep,
        vnCanonicalKeys: vnCanonical,
        baseSyllableIndex: syllableIndex
      )

      self.snapshotBox.replace(with: nextSnapshot)

      // EnVnReference is loaded outside the lexicon lock because it has its
      // own immutable snapshot and never blocks synchronous lookups here.
      if self.updatesSharedBilingualReference {
        EnVnReference.shared.load(
          en2vn: packageForBilingual?.enVnMapping,
          vn2en: packageForBilingual?.vnEnMapping
        )
      }

      completion?()
    }

    if RuntimeEnvironment.isRunningTests {
      reloadQueue.sync { performReload() }
    } else {
      reloadQueue.async {
        performReload()
      }
    }
  }

  func setUpdatePackageData(_ data: Data) throws {
    try updateClient.writePackageData(data)
    reload()
  }

  func cancelInFlightDownloads() {
    updateClient.cancelInFlightDownloads()
  }

  /// Auto-check & auto-apply dictionary update from GitHub.
  /// - Auto-throttled to once per 24h sau lần kiểm THÀNH CÔNG (unless `force = true`).
  /// - Lỗi mạng chỉ giãn nhịp 15 phút trong phiên để máy mở lúc offline không bị kẹt 24h.
  /// - Khi phát hiện version mới: tự tải + apply im lặng, không hỏi user.
  func checkAndPromptForDictionaryUpdate(force: Bool = false) {
    updateClient.checkForUpdate(
      force: force,
      currentVersion: { [weak self] in self?.snapshotVersions().vn ?? EmbeddedLexiconData.version },
      onNewPackageData: { [weak self] data in
        try self?.setUpdatePackageData(data)
      }
    )
  }

  private static func containsVietnameseToken(_ token: String, in snap: Snapshot) -> Bool {
    if snap.vnLexicon.containsNormalized(token) { return true }
    if VietnameseText.hasDiacritic(token),
       let canonical = VietnameseSyllableKey.canonicalKey(token) {
      return snap.vnCanonicalKeys.contains(canonical)
    }
    return false
  }

  /// Từ có trong từ điển Việt gốc (nhúng hoặc gói cập nhật), KHÔNG tính `personal.allow`
  /// (vốn cũng chứa từ tiếng Anh người dùng thêm), nhưng tôn trọng `personal.deny`.
  /// Khớp cả hai kiểu đặt dấu thanh cũ/mới (`khỏe` ≡ `khoẻ`) kể cả khi offline.
  func isBaseVietnameseWord(_ word: String) -> Bool {
    let token = word.nfcDictionaryToken
    if token.isEmpty { return false }

    if Self.isPersonalDictionaryEnabled {
      let personal = personalDictionary()
      if personal.isDenied(token) { return false }
    }

    return Self.containsVietnameseToken(token, in: currentSnapshot)
  }

  func isVietnameseWord(_ word: String) -> Bool {
    let token = word.nfcDictionaryToken
    if token.isEmpty { return false }

    if Self.isPersonalDictionaryEnabled {
      let personal = personalDictionary()
      if personal.isDenied(token) {
        return false
      }
      if personal.allow.contains(token) {
        return true
      }
    }

    return Self.containsVietnameseToken(token, in: currentSnapshot)
  }

  /// Âm tiết tiếng Việt CÓ NGHĨA trong từ điển (cho thống kê từ / `MeaningfulUsageModel`):
  /// - Tôn trọng `personal.deny`, không gộp từ điển cá nhân `allow`.
  /// - Không nhận chữ cái ASCII đơn (`a`, `i`…) hay chữ 1 ký tự có mũ mức sàn (`ă`, `â`, `ấ`…);
  ///   chữ 1 ký tự chỉ nhận nguyên âm độc lập thật trong `syllables.txt` có dấu (`ở`, `ý`, `ô`, `à`…).
  /// - Loại từ tiếng Anh thuần lọt vào gói (`internet`, `chocolate`, `trust`…): ASCII không nằm
  ///   trong `syllables.txt` chuẩn nhưng nằm trong từ điển tiếng Anh.
  /// - Khớp không phân biệt kiểu dấu cũ/mới.
  func isMeaningfulVietnameseSyllable(_ word: String) -> Bool {
    let token = word.nfcDictionaryToken
    guard !token.isEmpty, !token.contains(" ") else { return false }
    if Self.isPersonalDictionaryEnabled, personalDictionary().isDenied(token) {
      return false
    }
    guard let canonical = VietnameseSyllableKey.canonicalKey(token) else { return false }
    if token.count == 1 {
      // 44 nguyên âm đơn có dấu hợp lệ (42 trong `syllables.txt` + `ề`, `ệ` trong `ề à`/`ộ ệ`).
      guard VietnameseText.hasDiacritic(token),
            EmbeddedLexiconData.vietnameseWords.contains(token) || token == "ề" || token == "ệ"
      else { return false }
    }
    let snap = currentSnapshot
    if token.isASCIIAlphabeticWord,
       !EmbeddedLexiconData.vietnameseWords.contains(token),
       snap.enLexicon.containsNormalized(token) {
      return false
    }
    // Chỉ dùng `AutocorrectDictionary.shared` ở instance mặc định (bảo vệ máy còn gói v12 cũ,
    // đồng thời mở cho gói v14+ thêm âm tiết mới); instance cục bộ (trong test) dùng thẳng
    // `self.vnLexicon` để cô lập hoàn toàn.
    if updatesSharedBilingualReference, AutocorrectDictionary.shared.isLoaded {
      if AutocorrectDictionary.shared.containsSyllable(token) { return true }
      return snap.vnLexicon.version >= 14
        && (snap.vnLexicon.containsNormalized(token) || snap.vnCanonicalKeys.contains(canonical))
    }
    return snap.vnLexicon.containsNormalized(token)
      || (VietnameseText.hasDiacritic(token) && snap.vnCanonicalKeys.contains(canonical))
  }

  // MARK: - Âm tiết thật (chính sách "Từ lạ")

  /// Chỉ mục âm tiết của từ điển (chưa gồm từ điển cá nhân); `.empty` khi chưa dựng xong.
  func syllableIndex() -> SyllableIndex {
    currentSnapshot.baseSyllableIndex
  }

  /// `syllable` là âm tiết thật: theo từ điển, hoặc nằm trong danh sách cho phép / giữ
  /// của từ điển cá nhân (khi bật), nhưng tôn trọng danh sách chặn (`deny` / `denyCanonical`).
  /// Chỉ mục chưa dựng xong → `true` (không chặn nhầm).
  func isRealSyllable(_ syllable: String) -> Bool {
    let base = syllableIndex()
    if base.isEmpty { return true }
    let personalEnabled = Self.isPersonalDictionaryEnabled
    let personal = personalEnabled ? personalDictionary() : nil
    if let personal, personal.isDenied(syllable.nfcDictionaryToken) {
      return false
    }
    if base.isReal(syllable) { return true }
    guard let personalIndex = personal?.syllableIndex else { return false }
    return !personalIndex.isEmpty && personalIndex.isReal(syllable)
  }

  /// Chuỗi đang gõ dở còn đường tới một âm tiết thật (xem `SyllableIndex.canReach`).
  func canReachSyllable(_ partial: String) -> Bool {
    let base = syllableIndex()
    if base.isEmpty || base.canReach(partial) { return true }
    guard Self.isPersonalDictionaryEnabled else { return false }
    let personal = personalDictionary().syllableIndex
    return !personal.isEmpty && personal.canReach(partial)
  }

  func isEnglishWord(_ word: String) -> Bool {
    let token = word.normalizedDictionaryToken
    guard !token.isEmpty else { return false }
    return currentSnapshot.enLexicon.containsNormalized(token)
  }

  /// Từ tiếng Anh đã biết trong từ điển: gồm `enLexicon` (~10.9k từ từ gói cập nhật hoặc bản
  /// nhúng dự phòng `english-common.txt`) VÀ từ điển tham chiếu Anh–Việt `en_vn_mapping`
  /// (~3.0k từ bổ sung khi dùng `LexiconManager.shared` có gói cập nhật và `useEnVnReference` bật).
  /// Dùng thống nhất ở `CommitPolicy`, `SpellDecisionEngine`, `PersonalDictMiner` và `UsageStatistics`.
  func isKnownEnglish(
    _ word: String,
    useEnVnReference: Bool = LexiconManager.isEnVnReferenceEnabled
  ) -> Bool {
    let token = word.normalizedDictionaryToken
    guard !token.isEmpty else { return false }
    if currentSnapshot.enLexicon.containsNormalized(token) { return true }
    return updatesSharedBilingualReference && useEnVnReference
      && EnVnReference.shared.lookupEnglishNormalized(token) != nil
  }

  /// Đã nạp từ điển tiếng Anh đầy đủ (~10.9k từ từ gói cập nhật hoặc bản nhúng dự phòng
  /// `english-common.txt`), khác với danh sách xung đột hẹp (~246 từ).
  var hasFullEnglishDictionary: Bool {
    currentSnapshot.enLexicon.words.count >= 1000
  }

  /// Từ tiếng Anh có nghĩa trong từ điển (hoặc từ ASCII trong `userAllowWords` khi bật từ
  /// điển cá nhân) — dùng cho thống kê từ/cụm tiếng Anh và phân loại từ không dấu.
  func isMeaningfulEnglishWord(
    _ word: String,
    useEnVnReference: Bool = LexiconManager.isEnVnReferenceEnabled
  ) -> Bool {
    let token = word.nfcDictionaryToken
    guard token.count >= 2, token.isASCIIAlphabeticWord else { return false }
    if Self.isPersonalDictionaryEnabled {
      let personal = personalDictionary()
      if personal.isDenied(token) { return false }
      if personal.allow.contains(token) { return true }
    }
    return isKnownEnglish(token, useEnVnReference: useEnVnReference)
  }

  func shouldKeepVietnamese(_ word: String) -> Bool {
    let token = word.nfcDictionaryToken
    if token.isEmpty { return false }

    if Self.isPersonalDictionaryEnabled, personalDictionary().keep.contains(token) {
      return true
    }
    return currentSnapshot.keepLexicon.containsNormalized(token)
  }

  func shouldApplyLegacyRestore(transformed: String, rawInput: String) -> Bool {
    let normalizedTransformed = transformed.nfcDictionaryToken
    guard let expectedRaw = EmbeddedLexiconData.legacyRestorePairs[normalizedTransformed] else {
      return false
    }
    // 4.13: không restore khi transformed là từ VN hợp lệ ≥ 2 ký tự — cặp
    // "tê"→"tee" làm gõ "tê tay" + Space thành "tee tay". Cặp 1 ký tự
    // ("ò"→"of", "ì"→"if") giữ nguyên: "of"/"if" tiếng Anh phổ biến hơn hẳn.
    if normalizedTransformed.count >= 2, isVietnameseWord(normalizedTransformed) {
      return false
    }
    return expectedRaw == rawInput.normalizedDictionaryToken
  }

  func vietnameseWordsSnapshot() -> [String] {
    Array(currentSnapshot.vnLexicon.words)
  }

  /// Đọc nguyên tử `(version, source)` của từ điển Việt (tránh 2 lần khoá riêng lẻ).
  func vietnameseVersionSource() -> (version: Int, source: LexiconSource) {
    let vn = currentSnapshot.vnLexicon
    return (vn.version, vn.source)
  }

  /// Đọc nguyên tử `(version, source, words)` từ cùng một snapshot cho `SuggestionService`.
  func vietnameseWordsSnapshotWithMeta() -> (version: Int, source: LexiconSource, words: [String]) {
    let vn = currentSnapshot.vnLexicon
    return (vn.version, vn.source, Array(vn.words))
  }

  /// 1.7.10: snapshot từ điển EN trong bộ nhớ — dùng cho UI count + diag.
  func englishWordsSnapshot() -> [String] {
    Array(currentSnapshot.enLexicon.words)
  }

  /// 1.7.10: list HẸP cho instant-raw-restore tại typing time. Chỉ dùng
  /// `EmbeddedLexiconData.englishWords` (hand-curated cho cases
  /// thường conflict telex như "off", "ass", "of") + `userAllowWords`.
  /// KHÔNG dùng package EN (~10.9k từ) để tránh collision với telex stems
  /// ngắn (`cos`/`the`/`tie`/`hop`/`thee` → "có"/"thế"/"tiếng"/"họp"/"thế").
  /// Spell decision tại commit-time vẫn dùng `isEnglishWord(_)` full list.
  func isInstantRestoreEnglish(_ word: String) -> Bool {
    let token = word.nfcDictionaryToken
    guard !token.isEmpty else { return false }
    if Self.isPersonalDictionaryEnabled {
      let personal = personalDictionary()
      if personal.isDenied(token) { return false }
      if personal.allow.contains(token) { return true }
    }
    return EmbeddedLexiconData.englishWords.contains(token)
  }

  func snapshotVersions() -> (vn: Int, en: Int, keep: Int) {
    let snap = currentSnapshot
    return (snap.vnLexicon.version, snap.enLexicon.version, snap.keepLexicon.version)
  }

  /// Chỉ test gọi: kiểm gói nào (nhúng sẵn hay tải về) đang được dùng.
  func snapshotSources() -> (vn: LexiconSource, en: LexiconSource, keep: LexiconSource) {
    let snap = currentSnapshot
    return (snap.vnLexicon.source, snap.enLexicon.source, snap.keepLexicon.source)
  }
}
