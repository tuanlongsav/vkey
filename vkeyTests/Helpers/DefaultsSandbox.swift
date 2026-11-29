import Defaults
@testable import vkey

/// Chụp giá trị hiện tại của một số khoá `Defaults` để trả lại đúng giá trị cũ.
///
/// Dùng thay cho khối `let old… = Defaults[.x]` + `defer { Defaults[.x] = old… }`
/// (hàm test) và cặp `saved…` trong `setUp`/`tearDown` (lớp test):
///
///     let snapshot = DefaultsSnapshot(.spellCheckEnabled, .restorePolicy)
///     defer { snapshot.restore() }
///     Defaults[.spellCheckEnabled] = true
///
/// Chụp xảy ra ngay lúc khởi tạo, khôi phục xảy ra đúng lúc gọi `restore()` —
/// cùng thời điểm với khối viết tay trước đây.
final class DefaultsSnapshot {
  private var restorers: [() -> Void] = []

  init() {}

  init<each Value: Defaults.Serializable>(_ keys: repeat Defaults.Key<each Value>) {
    repeat save(each keys)
  }

  private func save<Value: Defaults.Serializable>(_ key: Defaults.Key<Value>) {
    let old = Defaults[key]
    restorers.append { Defaults[key] = old }
  }

  func restore() {
    for restorer in restorers.reversed() { restorer() }
  }
}

/// Đặt `key = value` trong lúc chạy `body`, rồi trả về giá trị cũ.
/// `withTonePlacement` / `withZWJF` trong `TypingTestHarness.swift` là hai ca riêng của hàm này.
func withDefault<Value: Defaults.Serializable>(
  _ key: Defaults.Key<Value>, _ value: Value, run body: () throws -> Void
) rethrows {
  let old = Defaults[key]
  Defaults[key] = value
  defer { Defaults[key] = old }
  try body()
}
