//
//  LockedSnapshot.swift
//  vkey
//
//  Hộp giữ ảnh chụp bất biến dưới khoá `OSAllocatedUnfairLock` cực ngắn:
//  đường nóng chỉ lấy tham chiếu snapshot rồi tra hoàn toàn ngoài khoá.
//

import os

final class LockedSnapshot<Value: Sendable>: @unchecked Sendable {
  private let lock: OSAllocatedUnfairLock<Value>

  init(_ initial: Value) {
    self.lock = OSAllocatedUnfairLock(initialState: initial)
  }

  var value: Value {
    lock.withLock { $0 }
  }

  func replace(with next: Value) {
    lock.withLock { $0 = next }
  }

  func mutate(_ body: (inout Value) -> Void) {
    lock.withLock(body)
  }
}
