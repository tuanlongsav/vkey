//
//  FocusContextTracker.swift
//  vkey
//
//  Theo dõi bundle ID và loại ô đang focus (đồng bộ trên đường gõ phím +
//  làm mới bất đồng bộ gộp nhịp kèm nhịp trễ 0,5s cho hộp thoại native).
//

import Foundation
import os

final class FocusContextTracker {

  /// Cached bundle ID của ô đang focus.
  private(set) var currentFocusedBundleId: String?

  /// Phân loại field đang focus (`webContent`, `nativePanel`, `windowField`, `unknown`).
  private(set) var currentFocusedFieldKind: Focused.FieldKind = .unknown {
    didSet {
      onFieldKindChange?(currentFocusedFieldKind)
    }
  }

  /// Gọi mỗi khi `currentFocusedFieldKind` thay đổi (đẩy sang `InputProcessor`).
  var onFieldKindChange: ((Focused.FieldKind) -> Void)?

  private struct RefreshState {
    var immediateQueued = false
    /// Generation tăng ở mọi lần focus thay đổi (`noteFocusedBundleId`, `syncForKeystroke`,
    /// `refreshAsync`) để kết quả AX nền trả về muộn không ghi đè focus mới hơn.
    var generation: UInt64 = 0
  }

  private let refreshQueue = DispatchQueue(
    label: "dev.longht.vkey.focusRefresh", qos: .userInteractive,
    autoreleaseFrequency: .workItem
  )
  private var pendingDelayedRefresh: DispatchWorkItem?
  private let refreshState = OSAllocatedUnfairLock(initialState: RefreshState())
  private let snapshotProvider: (Float) -> Focused.FocusSnapshot

  init(
    snapshotProvider: @escaping (Float) -> Focused.FocusSnapshot = {
      Focused.snapshot(timeout: $0)
    }
  ) {
    self.snapshotProvider = snapshotProvider
  }

  func noteFocusedBundleId(_ bid: String) {
    refreshState.withLock { $0.generation &+= 1 }
    currentFocusedBundleId = bid
  }

  /// Snapshot AX đồng bộ ngay trước transform (chạy trên tap thread với `hotPathAXTimeout`).
  /// Trả về chính snapshot đó để người gọi khỏi hỏi AX lần nữa (Smart Switch / overlay).
  @discardableResult
  func syncForKeystroke() -> Focused.FocusSnapshot {
    refreshState.withLock { $0.generation &+= 1 }
    let snap = snapshotProvider(Focused.hotPathAXTimeout)
    if let bid = snap.bundleId {
      currentFocusedBundleId = bid
    }
    currentFocusedFieldKind = snap.fieldKind
    return snap
  }

  /// Làm mới bất đồng bộ (gộp nhịp ngay + nhịp trễ 0,5s bắt hộp thoại Save/Open panel).
  /// Xoá đệm phân loại ô theo phần tử (GĐ3): mọi tín hiệu focus có thể đổi — click,
  /// Tab/Return/Esc/mũi tên, phím ⌘ — buộc lần chụp kế tiếp leo lại cây.
  func refreshAsync() {
    Focused.invalidateFieldKindCache()
    let alreadyQueued = refreshState.withLock { state -> Bool in
      state.generation &+= 1
      let prev = state.immediateQueued
      state.immediateQueued = true
      return prev
    }
    if !alreadyQueued {
      refreshQueue.async { [weak self] in
        guard let self else { return }
        self.refreshState.withLock { $0.immediateQueued = false }
        self.performRefresh()
      }
    }

    pendingDelayedRefresh?.cancel()
    let delayed = DispatchWorkItem { [weak self] in
      self?.performRefresh()
    }
    pendingDelayedRefresh = delayed
    refreshQueue.asyncAfter(deadline: .now() + 0.5, execute: delayed)
  }

  private func performRefresh() {
    let capturedGeneration = refreshState.withLock { $0.generation }
    // Chạy trên queue nền (ngoài tap thread) → dùng ngân sách nền `defaultAXTimeout` (0,1s).
    let snap = snapshotProvider(Focused.defaultAXTimeout)
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      let latestGeneration = self.refreshState.withLock { $0.generation }
      guard latestGeneration == capturedGeneration else { return }
      self.currentFocusedBundleId = snap.bundleId
      self.currentFocusedFieldKind = snap.fieldKind
    }
  }
}
