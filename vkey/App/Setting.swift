//
//  Setting.swift
//  vkey
//
//  Defaults keys, KeyboardShortcuts names, Bundle version metadata,
//  and Engine ↔ Defaults bridges.
//

import AppKit
import Defaults
import Foundation
import KeyboardShortcuts
import VKeyCore

extension Bundle {
  public var appBuild: String { getInfo("CFBundleVersion") }
  public var appVersionLong: String { getInfo("CFBundleShortVersionString") }

  fileprivate func getInfo(_ str: String) -> String { infoDictionary?[str] as? String ?? "⚠️" }
}

extension KeyboardShortcuts.Name {
  static let toggleInputMode = Self("toggleInputMode")
}

/// Default modifier-only hotkey cho VI/EN toggle: **Shift + Option** (⇧⌥).
private let kDefaultModifierOnlyMask: Int =
  Int(NSEvent.ModifierFlags.shift.rawValue) | Int(NSEvent.ModifierFlags.option.rawValue)

/// 6.0: giá trị hợp lệ của `Defaults[.keepWordModifier]` (chạm một phím ⌃ hoặc ⌥; 0 = tắt).
enum KeepWordModifier {
  static let off = 0
  static let control = Int(NSEvent.ModifierFlags.control.rawValue)
  static let option = Int(NSEvent.ModifierFlags.option.rawValue)

  static func isValid(_ mask: Int) -> Bool { [off, control, option].contains(mask) }
}

extension TypingMethods: Defaults.Serializable {}
extension UnknownSyllablePolicy: Defaults.Serializable {}
extension RestorePolicy: Defaults.Serializable {}
extension Macro: Defaults.Serializable {}

extension EngineOptions {
  /// Dựng mỗi phím (`TypingEnvironment.current`) nên đọc qua cache, làm mới đồng bộ khi một
  /// khoá nguồn đổi (KVO của `DefaultsDerivedCache`).
  static var currentFromDefaults: EngineOptions { optionsCache.value }

  private static let optionsCache = DefaultsDerivedCache<EngineOptions>(
    .autoTypoCorrection, .newStyleTonePlacement, .freeMarkModeEnabled, .allowedZWJF,
    .quickInitialDoubles, .quickConsonants, .typingMethod
  ) {
    EngineOptions(
      autoTypoCorrection: Defaults[.autoTypoCorrection],
      newStyleTonePlacement: Defaults[.newStyleTonePlacement],
      freeMarkModeEnabled: Defaults[.freeMarkModeEnabled],
      allowedZWJF: Defaults[.allowedZWJF],
      quickInitialDoubles: Defaults[.quickInitialDoubles],
      quickConsonants: Defaults[.quickConsonants],
      typingMethod: Defaults[.typingMethod]
    )
  }
}

/// GĐ3 (12/2026): công tắc mà event tap đọc MỖI event (EventHook) hoặc đường gõ đọc mỗi
/// ký tự / mỗi lần xuống từ (`InputProcessor`). Đọc `Defaults[...]` thẳng là một lần
/// tra `UserDefaults` + giải mã mỗi khoá; đợt 6.0 đã đo hai công tắc đọc thẳng làm gõ cả
/// từ chậm 8–10 %. Một bộ đệm chung, KVO làm mới đồng bộ khi bất kỳ khoá nguồn nào đổi.
struct HotPathFlags: Sendable {
  let modifierOnlyToggleHotkey: Int
  let keepWordModifier: Int
  let smartSwitchEnabled: Bool
  let autoCapitalizeEnabled: Bool
  let spellCheckEnabled: Bool
  let statisticsEnabled: Bool
  let phraseRetroCorrection: Bool
  let macroEnabled: Bool
  let autoApplyHighConfidenceSuggestion: Bool

  static var current: HotPathFlags { cache.value }

  private static let cache = DefaultsDerivedCache<HotPathFlags>(
    .modifierOnlyToggleHotkey, .keepWordModifier, .smartSwitchEnabled, .autoCapitalizeEnabled,
    .spellCheckEnabled, .statisticsEnabled, .phraseRetroCorrection, .macroEnabled,
    .autoApplyHighConfidenceSuggestion
  ) {
    HotPathFlags(
      modifierOnlyToggleHotkey: Defaults[.modifierOnlyToggleHotkey],
      keepWordModifier: Defaults[.keepWordModifier],
      smartSwitchEnabled: Defaults[.smartSwitchEnabled],
      autoCapitalizeEnabled: Defaults[.autoCapitalizeEnabled],
      spellCheckEnabled: Defaults[.spellCheckEnabled],
      statisticsEnabled: Defaults[.statisticsEnabled],
      phraseRetroCorrection: Defaults[.phraseRetroCorrection],
      macroEnabled: Defaults[.macroEnabled],
      autoApplyHighConfidenceSuggestion: Defaults[.autoApplyHighConfidenceSuggestion]
    )
  }
}

extension Defaults.Keys {
  // MARK: - Appearance & Theme
  static let uiTheme = Key<UITheme>("ui-theme", default: .tonal)
  static let appearanceMode = Key<AppearanceMode>("appearance-mode", default: .auto)
  static let themeConfigs = Key<[String: ThemeConfig]>("theme-configs", default: [
    UITheme.tonal.rawValue: .tonalDefault,
    UITheme.glass.rawValue: .glassDefault,
    UITheme.neural.rawValue: .neuralDefault,
  ])

  // MARK: - Core Typing Engine
  static let currentVersion = Key<String>("current-version", default: "0.1")
  static let typingMethod = Key<TypingMethods>("typing-method", default: .Telex)
  /// Việt/Anh người dùng chọn lần cuối; mở lại app giữ nguyên (trước 6.2 luôn bật Việt).
  static let lastUserEnabled = Key<Bool>("last-user-enabled", default: true)
  static let allowedZWJF = Key<Bool>("allowed-zwjf", default: true)
  static let newStyleTonePlacement = Key<Bool>("new-style-tone-placement", default: true)
  static let autoTypoCorrection = Key<Bool>("auto-typo-correction", default: true)
  static let autoCapitalizeEnabled = Key<Bool>("auto-capitalize-enabled", default: true)
  /// "Cho phép âm tiết ngoài từ điển" (5.0; trước là "Đặt dấu tự do"). Vị trí phím dấu tự do là
  /// mặc định; công tắc này chỉ bỏ kiểm tra âm tiết và miễn chính sách "Từ lạ". Giữ tên khoá lưu cũ.
  static let freeMarkModeEnabled = Key<Bool>("free-mark-mode-enabled", default: false)
  /// 6.0: gõ tắt kiểu UniKey (chỉ Telex, mặc định tắt) — xem `VKeyCore/Engine/QuickTelex.swift`.
  static let quickInitialDoubles = Key<Bool>("quick-initial-doubles", default: false)
  static let quickConsonants = Key<Bool>("quick-consonants", default: false)
  static let nonLatinIMEAutoDisable = Key<Bool>("non-latin-ime-auto-disable", default: true)

  // MARK: - Hotkeys & HUD
  static let modifierOnlyToggleHotkey = Key<Int>(
    "modifier-only-toggle-hotkey",
    default: kDefaultModifierOnlyMask
  )
  /// 6.0: chạm-thả phím bổ trợ này giữa từ → từ đó bỏ qua kiểm tra chính tả / Từ lạ / tự sửa /
  /// macro khi xuống từ. Mặt nạ `NSEvent.ModifierFlags` của ⌃ hoặc ⌥; 0 = tắt (mặc định).
  static let keepWordModifier = Key<Int>("keep-word-modifier", default: 0)
  static let hudEnabled = Key<Bool>("hud-enabled", default: true)
  static let hudOpacityPercent = Key<Int>("hud-opacity-percent", default: 75)

  // MARK: - Smart Switch & Per-App Sending
  static let smartSwitchEnabled = Key<Bool>("smart-switch-enabled", default: true)
  /// Danh sách cũ pre-1.7.0 — chỉ giữ để `StartupMigrations.migrateLegacySmartSwitchApps()`
  /// và import backup v1 chuyển đổi sang `appSmartSwitchConfigs`.
  static let smartSwitchApps = Key<[String]>("smart-switch-apps", default: [])
  static let didMigrateSpotlightKeepMode = Key<Bool>("did-migrate-spotlight-keep-mode", default: false)
  static let didMigrateLaunchersKeepMode = Key<Bool>("did-migrate-launchers-keep-mode", default: false)
  static let appSmartSwitchConfigs = Key<[String: AppSmartSwitchConfig]>(
    "app-smart-switch-configs",
    default: [:]
  )
  static let appSendingModes = Key<[String: AppSendingMode]>("app-sending-modes", default: [:])

  // MARK: - Macros
  static let macros = Key<[Macro]>("macros", default: [])
  static let macroEnabled = Key<Bool>("macro-enabled", default: true)
  static let macrosSeeded = Key<Bool>("macros-seeded", default: false)
  static let defaultMacrosVersion = Key<Int>("default-macros-version", default: 0)

  // MARK: - Spell Check & Personal Dictionary
  static let spellCheckEnabled = Key<Bool>("spell-check-enabled", default: true)
  static let englishAutoRestoreEnabled = Key<Bool>("english-auto-restore-enabled", default: true)
  static let restorePolicy = Key<RestorePolicy>("restore-policy", default: .vietnameseFirst)
  static let unknownSyllablePolicy = Key<UnknownSyllablePolicy>(
    "unknown-syllable-policy", default: .restoreRaw)
  static let suggestionEnabled = Key<Bool>("suggestion-enabled", default: true)
  /// Chuỗi phím thô người dùng đã hoàn tác tự sửa (⌫ ngay sau): không tự sửa lại. ≤ 500,
  /// chữ thường. Danh sách riêng của bộ tự sửa, không thuộc từ điển cá nhân.
  static let typoCorrectionExceptions = Key<[String]>("typo-correction-exceptions", default: [])
  /// 6.4: phím thô vừa ⌫ hoàn tác tự sửa LẦN ĐẦU — phải hoàn tác lần nữa mới vào
  /// `typoCorrectionExceptions` (⌫ ngay sau Space hay chỉ để xoá dấu cách / thêm dấu câu).
  /// ≤ 200, chữ thường.
  static let typoUndoOnce = Key<[String]>("typo-undo-once", default: [])
  /// 6.4: đã chuyển danh sách "Chữ không tự sửa" cũ (nhớ sau một lần ⌫) sang `typoUndoOnce`.
  static let didMigrateTypoUndoOnce = Key<Bool>("did-migrate-typo-undo-once", default: false)
  static let autoApplyHighConfidenceSuggestion = Key<Bool>(
    "auto-apply-high-confidence-suggestion",
    default: true
  )
  /// Sửa ngược từ trước không có thật khi từ vừa gõ ghép thành cụm với một cách sửa của
  /// nó (`hojc sinh` → "học sinh"). Cần "Tự sửa khi xuống từ".
  static let phraseRetroCorrection = Key<Bool>("phrase-retro-correction", default: true)
  /// Tự sửa thử thay một chữ bằng phím kề QWERTY (chỉ khi khớp cụm với từ trước).
  static let adjacentKeyCorrection = Key<Bool>("adjacent-key-correction", default: true)
  /// Sửa cả chữ CÓ THẬT khi nó không thành cụm với từ trước, còn một cách sửa một phím của
  /// nó thì thành cụm người dùng hay gõ (`tương` + `tuwju` "tựu" → "tự"). Cần thống kê.
  static let realWordHabitCorrection = Key<Bool>("real-word-habit-correction", default: true)
  static let useEnVnReference = Key<Bool>("use-en-vn-reference", default: true)
  static let personalDictionaryEnabled = Key<Bool>("personal-dictionary-enabled", default: true)
  static let userAllowWords = Key<[String]>("user-allow-words", default: [])
  static let userKeepWords = Key<[String]>("user-keep-words", default: [])
  static let userDenyWords = Key<[String]>("user-deny-words", default: [])
  static let pendingDictSuggestions = Key<[PendingDictSuggestion]>(
    "pending-dict-suggestions",
    default: []
  )
  static let autoPersonalDictFeedback = Key<Bool>("auto-personal-dict-feedback", default: true)
  static let lastDictionaryCheckDate = Key<Date?>("last-dictionary-check-date", default: nil)

  // MARK: - Statistics & Updates
  static let statisticsEnabled = Key<Bool>("statistics-enabled", default: true)
  static let lastFeedbackWeekId = Key<String>("last-feedback-week-id", default: "")
  static let autoBackupOnUpgrade = Key<Bool>("auto-backup-on-upgrade", default: true)
  static let lastUpdateCheckDate = Key<Date?>("last-update-check-date", default: nil)
  static let autoUpdateEnabled = Key<Bool>("auto-update-enabled", default: true)
  /// 6.0: cho phép lệnh `vkey://` (trang web / ứng dụng khác mở được link) — mặc định tắt.
  static let urlSchemeEnabled = Key<Bool>("url-scheme-enabled", default: false)
  static let pendingUpdateSuccessHUDVersion = Key<String>(
    "pending-update-success-hud-version",
    default: ""
  )
}
