//
//  TypingMethod.swift
//  vkey
//
//  Created by KhanhIceTea on 27/02/2024.
//

import Foundation

/// TypingMethods - Các kiểu gõ tiếng Việt được hỗ trợ.
/// (`Defaults.Serializable` conformance nằm ở `App/Setting.swift` để `Engine/` thuần Foundation.)
public enum TypingMethods: String, CaseIterable, Sendable {
  case Telex = "Telex"
  case VNI = "VNI"

  /// Engine mới cho kiểu gõ này (mỗi lần gọi một instance riêng).
  public func makeEngine() -> TypingMethod {
    switch self {
    case .Telex: return makeTelexEngine()
    case .VNI: return makeVNIEngine()
    }
  }
}

// Ở phạm vi tệp: trong `TypingMethods`, tên `Telex` / `VNI` chỉ case của enum, không phải lớp.
private func makeTelexEngine() -> TypingMethod { Telex() }
private func makeVNIEngine() -> TypingMethod { VNI() }

/// TypingMethod - Protocol cho các phương thức gõ tiếng Việt
public protocol TypingMethod {
  /// Kiểu gõ tương ứng (`.Telex` hoặc `.VNI`).
  var methodKind: TypingMethods { get }

  /// Kiểm tra có nên dừng xử lý không (ví dụ: gõ đúp để hủy dấu)
  func shouldStopProcessing(keyStr: String) -> Bool

  /// Xử lý ký tự nhập vào - trả về state mới thay vì mutate
  func push(
    char: Character,
    state: TiengVietState,
    options: EngineOptions
  ) -> (state: TiengVietState, appliedMark: Bool)

  /// Xóa ký tự cuối cùng - trả về state mới
  func pop(state: TiengVietState, options: EngineOptions) -> TiengVietState
}

extension TypingMethod {
  public var methodKind: TypingMethods { .Telex }

  public func push(char: Character, state: TiengVietState) -> (state: TiengVietState, appliedMark: Bool) {
    var opts = EngineOptions.default
    opts.typingMethod = methodKind
    return push(char: char, state: state, options: opts)
  }

  public func pop(state: TiengVietState, options: EngineOptions) -> TiengVietState {
    var opts = options
    opts.typingMethod = methodKind
    return state.pop(options: opts)
  }

  public func pop(state: TiengVietState) -> TiengVietState {
    var opts = EngineOptions.default
    opts.typingMethod = methodKind
    return pop(state: state, options: opts)
  }

  /// Tiền xử lý dùng chung cho Telex và VNI:
  /// 1. Bỏ qua áp dấu khi `conLai` không rỗng.
  /// 2. Gạch D trực tiếp (`dd` / `d9`) ngay sau phụ âm đầu `d`/`D`.
  /// 3. Late D toggle ở cuối từ (`dinhjd` / `dinh9`).
  public func tryCommonPushPrefix(
    char: Character,
    state: TiengVietState,
    dTriggerChars: Set<Character>,
    options: EngineOptions
  ) -> (state: TiengVietState, appliedMark: Bool)? {
    let thanhPhan = state.thanhPhanTieng

    if !thanhPhan.conLai.isEmpty {
      return (state.push(char, options: options), false)
    }

    if state.chuKhongDau.count == 1,
       let chuCaiDau = state.chuKhongDau.first,
       (chuCaiDau == "d" || chuCaiDau == "D"),
       dTriggerChars.contains(char)
    {
      return (state.withGachD(), true)
    }

    if let toggled = state.tryLateDToggle(char: char, triggerChars: dTriggerChars, options: options) {
      return (toggled, true)
    }

    return nil
  }

  /// Khung `shouldStopProcessing` dùng chung giữa Telex và VNI:
  /// - khớp hậu tố huỷ trực tiếp (`simpleCancelSuffixes`);
  /// - tuỳ chọn dừng khi kết thúc bằng chữ số (Telex);
  /// - hậu tố huỷ `đ` (`dd` / `99`) khi tiền tố mở đầu bằng `"d"`;
  /// - hậu tố huỷ mũ đúp khi tiền tố chứa nguyên âm tương ứng.
  func matchesStopPattern(
    keyStr: String,
    simpleCancelSuffixes: [String],
    stopOnTrailingNumber: Bool = false,
    dCancelSuffix: String,
    circumflexCancelRules: [(suffix: String, requiredAny: [Character])]
  ) -> Bool {
    let lower = keyStr.lowercased()
    if simpleCancelSuffixes.contains(where: { lower.hasSuffix($0) }) {
      return true
    }
    if stopOnTrailingNumber, let last = lower.last, last.isNumber {
      return true
    }
    for rule in circumflexCancelRules where lower.hasSuffix(rule.suffix) {
      let prefix = lower.dropLast(rule.suffix.count)
      return rule.requiredAny.contains { prefix.contains($0) }
    }
    if lower.hasSuffix(dCancelSuffix) {
      return lower.dropLast(dCancelSuffix.count).hasPrefix("d")
    }
    return false
  }

  /// Áp dấu móc (`w` Telex / `7` VNI) kèm luật giữ móc trên `uo`.
  func applyHornMark(to state: TiengVietState) -> (state: TiengVietState, appliedMark: Bool) {
    if let giuNguyen = state.giuMuMocTrenUO() {
      return (giuNguyen, true)
    }
    return (state.withMu(.muMoc), true)
  }
}
