//
//  FocusedFieldClassifier.swift
//  vkey
//

import Foundation
import VKeyCore

/// Từ app đang gõ + loại ô đang focus → trục chuẩn hoá (NFC/NFD) và cờ browser-chrome
/// của một `EmitPlan`. Bảng phân loại app nằm ở `AppCompatibilityRegistry`.
enum FocusedFieldClassifier {
  static func emitPlan(fieldKind: Focused.FieldKind, bundleId: String) -> EmitPlan {
    EmitPlan(
      usesNFC: usesNFC(fieldKind: fieldKind, bundleId: bundleId),
      fieldIsBrowserChrome: isBrowserChrome(fieldKind: fieldKind, bundleId: bundleId)
    )
  }

  static func usesNFC(fieldKind: Focused.FieldKind, bundleId: String) -> Bool {
    if AppCompatibilityRegistry.usesNFCGraphemeStorage(bundleId: bundleId) { return true }
    switch fieldKind {
    case .webContent, .unknown:
      return AppCompatibilityRegistry.isBrowserApp(bundleId: bundleId)
    case .nativePanel, .windowField:
      return true
    }
  }

  static func isBrowserChrome(fieldKind: Focused.FieldKind, bundleId: String) -> Bool {
    fieldKind == .windowField
      && !AppCompatibilityRegistry.usesNFCGraphemeStorage(bundleId: bundleId)
  }
}
