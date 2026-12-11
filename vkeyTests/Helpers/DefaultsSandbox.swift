import Defaults
import Foundation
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
    // Khoá chưa từng lưu ở miền bền thì trả về "chưa lưu" (xoá khoá), không ghi tường minh giá
    // trị mặc định: mỗi lượt test không để lại khoá mới trong miền dùng chung `dev.longht.vkey.dev`.
    let wasStored = Self.persistentDomain()[key.name] != nil
    restorers.append {
      if wasStored { Defaults[key] = old } else { Defaults.reset(key) }
    }
  }

  private static func persistentDomain() -> [String: Any] {
    guard let id = Bundle.main.bundleIdentifier else { return [:] }
    return UserDefaults.standard.persistentDomain(forName: id) ?? [:]
  }

  func restore() {
    for restorer in restorers.reversed() { restorer() }
  }
}

/// `UserDefaults` chỉ trong bộ nhớ: không tạo tệp `.plist` nào, không đụng cfprefsd. Một suite có
/// tên (`UserDefaults(suiteName: "x")`) thì có — `removePersistentDomain` xoá khoá nhưng vẫn để lại
/// tệp rỗng `~/Library/Preferences/x.plist` sau mỗi lượt test.
final class InMemoryUserDefaults: UserDefaults {
  private var store: [String: Any] = [:]

  init() { super.init(suiteName: nil)! }

  override func object(forKey defaultName: String) -> Any? { store[defaultName] }
  override func set(_ value: Any?, forKey defaultName: String) { store[defaultName] = value }
  override func set(_ value: Bool, forKey defaultName: String) { store[defaultName] = value }
  override func set(_ value: Int, forKey defaultName: String) { store[defaultName] = value }
  override func set(_ value: Double, forKey defaultName: String) { store[defaultName] = value }
  override func removeObject(forKey defaultName: String) { store[defaultName] = nil }
}

/// Ghim giá trị một số khoá `Defaults` cho RIÊNG tiến trình này, không ghi gì vào miền bền.
///
/// Mọi bản build test (mọi worktree, mọi lượt `xcodebuild test` chạy song song, cả bản Debug
/// đang mở) dùng chung miền `dev.longht.vkey.dev`; một tiến trình ghi khoá ở đó thì tiến trình
/// kia thấy ngay (cfprefsd + KVO làm mới `DefaultsDerivedCache`). Bộ ghim đặt giá trị vào
/// `NSArgumentDomain` (miền tạm, chỉ trong bộ nhớ tiến trình, ưu tiên cao nhất khi đọc) nên mọi
/// lần ghi vào miền bền — của tiến trình khác hay của chính mình — đều bị che. Đặt / gỡ miền
/// tạm có phát KVO, nên các bộ đệm dẫn xuất đọc lại đúng giá trị ghim.
///
///     let pins = PinnedDefaults()
///     pins.pin(.allowedZWJF, true)
///     pins.apply()
///     defer { pins.restore() }
final class PinnedDefaults {
  private var values: [String: Any] = [:]
  private var previousArguments: [String: Any]?
  /// Lấy dạng lưu (đã tuần tự hoá) của giá trị qua chính thư viện `Defaults`, không ghi đĩa.
  private let serializer = InMemoryUserDefaults()

  init() {}

  /// Tên các khoá đã ghim (giá trị tuần tự hoá được).
  var pinnedKeyNames: Set<String> { Set(values.keys) }

  func pin<Value: Defaults.Serializable>(_ key: Defaults.Key<Value>, _ value: Value) {
    serializer[key] = value
    values[key.name] = serializer.object(forKey: key.name)
  }

  /// Ghim chính giá trị mặc định khai báo của khoá (bỏ qua mọi giá trị đang lưu ở miền chung).
  func pinDefault<Value: Defaults.Serializable>(_ key: Defaults.Key<Value>) {
    pin(key, key.defaultValue)
  }

  func apply() {
    let ud = UserDefaults.standard
    let current = ud.volatileDomain(forName: UserDefaults.argumentDomain)
    if previousArguments == nil { previousArguments = current }
    ud.setVolatileDomain(current.merging(values) { _, pinned in pinned }, forName: UserDefaults.argumentDomain)
  }

  func restore() {
    guard let previousArguments else { return }
    UserDefaults.standard.setVolatileDomain(previousArguments, forName: UserDefaults.argumentDomain)
    self.previousArguments = nil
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
