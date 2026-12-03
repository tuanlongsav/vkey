//
//  ModifierHotkeyTracker.swift
//  vkey
//
//  Máy trạng thái phát hiện phím tắt chỉ-modifier (mặc định ⇧⌥) trong event tap.
//

import AppKit
import CoreGraphics
import Foundation

struct ModifierHotkeyTracker {
  /// Bit mask các modifier được theo dõi (khớp cả `CGEventFlags` và `NSEvent.ModifierFlags`).
  static let trackedModifierMask: UInt64 =
    UInt64(NSEvent.ModifierFlags.command.rawValue) |
    UInt64(NSEvent.ModifierFlags.option.rawValue) |
    UInt64(NSEvent.ModifierFlags.control.rawValue) |
    UInt64(NSEvent.ModifierFlags.shift.rawValue)

  var armedMask: UInt64 = 0
  var keyUsedDuringArm = false
  /// Modifier đang giữ ở lần gọi trước (cho `armsOnlyFromRest`).
  private var previousMods: UInt64 = 0

  mutating func reset(currentMods: UInt64? = nil) {
    armedMask = 0
    keyUsedDuringArm = false
    if let currentMods { previousMods = currentMods }
  }

  /// Armed khi `currentMods == modifierTarget`, huỷ nếu có phím/click xen giữa
  /// hoặc thêm modifier lạ, bắn khi thả sạch (`currentMods == 0`).
  ///
  /// `armsOnlyFromRest`: chỉ arm khi ngay trước đó không giữ modifier nào — chạm-thả
  /// ĐÚNG một phím (6.0 "giữ nguyên từ"), để thả dở một tổ hợp (⇧⌥ thả ⇧ trước còn ⌥)
  /// không bị tính là chạm ⌥.
  @discardableResult
  mutating func handle(
    type: CGEventType,
    currentMods: UInt64,
    modifierTarget: UInt64,
    armsOnlyFromRest: Bool = false
  ) -> Bool {
    let cameFromRest = previousMods == 0
    previousMods = currentMods
    if armedMask != 0 && armedMask != modifierTarget {
      reset()
    }
    guard modifierTarget != 0 else { return false }

    if type == .flagsChanged {
      if armedMask == 0 {
        if currentMods == modifierTarget, !armsOnlyFromRest || cameFromRest {
          armedMask = modifierTarget
          keyUsedDuringArm = false
        }
        return false
      }

      let hasExtraModifier = (currentMods & ~armedMask) != 0
      if hasExtraModifier {
        reset()
        return false
      }

      if currentMods == 0 {
        let fire = !keyUsedDuringArm && armedMask == modifierTarget
        reset()
        return fire
      }

      return false
    }

    let usesHeldModifiers =
      type == .keyDown || type == .leftMouseDown || type == .rightMouseDown
    if usesHeldModifiers && armedMask != 0 {
      keyUsedDuringArm = true
    }

    return false
  }
}
