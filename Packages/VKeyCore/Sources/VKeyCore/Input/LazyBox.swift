//
//  LazyBox.swift
//  VKeyCore
//

import Foundation

/// Giá trị tính lười, nhớ sau lần đọc đầu (dùng trong một lần xét phím kết từ).
public final class LazyBox<Value> {
  private var cached: Value?
  private let make: () -> Value

  public init(_ make: @escaping () -> Value) { self.make = make }

  public func value() -> Value {
    if let cached { return cached }
    let v = make()
    cached = v
    return v
  }
}
