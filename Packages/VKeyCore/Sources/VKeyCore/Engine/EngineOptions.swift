//
//  EngineOptions.swift
//  vkey
//
//  Immutable configuration value passed into the Vietnamese typing engine.
//  Keeps the core (`VKeyCore`) 100% pure Foundation (zero `Defaults` or AppKit imports).
//

import Foundation

public struct EngineOptions: Equatable, Sendable {
  public var autoTypoCorrection: Bool = true
  public var newStyleTonePlacement: Bool = true
  public var freeMarkModeEnabled: Bool = false
  public var allowedZWJF: Bool = true
  /// Gõ tắt phụ âm đầu kiểu UniKey (chỉ Telex): `cc→ch gg→gi kk→kh nn→ng qq→qu pp→ph tt→th`.
  public var quickInitialDoubles: Bool = false
  /// Phụ âm đầu/cuối nhanh kiểu UniKey (chỉ Telex): đầu `f→ph j→gi w→qu`, cuối `g→ng h→nh k→ch`.
  public var quickConsonants: Bool = false
  /// Kiểu gõ đang hoạt động (Telex / VNI) để Parser & Validator chỉ nhận đúng bộ phím thanh tương ứng.
  public var typingMethod: TypingMethods = .Telex

  public init(
    autoTypoCorrection: Bool = true,
    newStyleTonePlacement: Bool = true,
    freeMarkModeEnabled: Bool = false,
    allowedZWJF: Bool = true,
    quickInitialDoubles: Bool = false,
    quickConsonants: Bool = false,
    typingMethod: TypingMethods = .Telex
  ) {
    self.autoTypoCorrection = autoTypoCorrection
    self.newStyleTonePlacement = newStyleTonePlacement
    self.freeMarkModeEnabled = freeMarkModeEnabled
    self.allowedZWJF = allowedZWJF
    self.quickInitialDoubles = quickInitialDoubles
    self.quickConsonants = quickConsonants
    self.typingMethod = typingMethod
  }

  /// Có bật kiểu gõ tắt nào không (đường gõ bỏ qua hẳn khi cả hai tắt).
  public var hasQuickTyping: Bool { quickInitialDoubles || quickConsonants }

  public static let `default` = EngineOptions()
}
