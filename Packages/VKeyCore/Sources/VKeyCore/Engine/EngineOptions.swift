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

  public init(
    autoTypoCorrection: Bool = true,
    newStyleTonePlacement: Bool = true,
    freeMarkModeEnabled: Bool = false,
    allowedZWJF: Bool = true
  ) {
    self.autoTypoCorrection = autoTypoCorrection
    self.newStyleTonePlacement = newStyleTonePlacement
    self.freeMarkModeEnabled = freeMarkModeEnabled
    self.allowedZWJF = allowedZWJF
  }

  public static let `default` = EngineOptions()
}
