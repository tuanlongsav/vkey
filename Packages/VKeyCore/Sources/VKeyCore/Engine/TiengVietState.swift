//
//  TiengVietState.swift
//  vkey
//
//  Trạng thái bất biến của âm tiết tiếng Việt (Immutable state, pure Foundation)
//

import Foundation

/// TiengVietState - Container trạng thái bất biến
public struct TiengVietState {
  public let chuKhongDau: [Character]
  public let dauThanh: DauThanh
  public let dauMu: DauMu
  public let gachD: Bool
  public let daGoPhimDauThanh: Bool
  public let viTriGoDauThanh: Int
  /// Số ký tự của `chuKhongDau` tại thời điểm đặt/xác nhận `dauMu` gần nhất (`-1` khi không mũ).
  /// Dùng để phân biệt gõ móc riêng cho `u` rồi `o` (`duwow`, `d9u7o7`: `chuKhongDau.count > viTriGoDauMu`)
  /// với gõ đúp huỷ móc trên `uo` (`tuoww`, `tuo77`: `chuKhongDau.count == viTriGoDauMu`).
  public let viTriGoDauMu: Int
  public let nguyenAmTuSinhTuW: Bool
  private let _cachedThanhPhan: ThanhPhanTieng?

  public static let empty = TiengVietState(
    chuKhongDau: [],
    dauThanh: .bang,
    dauMu: .khongMu,
    gachD: false,
    daGoPhimDauThanh: false,
    viTriGoDauThanh: -1,
    viTriGoDauMu: -1,
    nguyenAmTuSinhTuW: false,
    cachedThanhPhan: ThanhPhanTieng(phuAmDau: [], nguyenAm: [], phuAmCuoi: [], conLai: [])
  )

  private init(
    chuKhongDau: [Character],
    dauThanh: DauThanh,
    dauMu: DauMu,
    gachD: Bool,
    daGoPhimDauThanh: Bool,
    viTriGoDauThanh: Int,
    viTriGoDauMu: Int,
    nguyenAmTuSinhTuW: Bool,
    cachedThanhPhan: ThanhPhanTieng?
  ) {
    self.chuKhongDau = chuKhongDau
    self.dauThanh = dauThanh
    self.dauMu = dauMu
    self.gachD = gachD
    self.daGoPhimDauThanh = daGoPhimDauThanh
    self.viTriGoDauThanh = viTriGoDauThanh
    self.viTriGoDauMu = viTriGoDauMu
    self.nguyenAmTuSinhTuW = nguyenAmTuSinhTuW
    self._cachedThanhPhan = cachedThanhPhan
  }

  // MARK: - Computed Properties

  public var thanhPhanTieng: ThanhPhanTieng {
    _cachedThanhPhan ?? TiengVietParser.parse(chuKhongDau)
  }

  /// Chuỗi đã biến đổi với dấu tiếng Việt (mặc định dùng `EngineOptions.default`).
  public var transformed: String {
    transformed(options: .default)
  }

  public func transformed(options: EngineOptions) -> String {
    if isBlank { return "" }

    // Auto-correct missing 'ê' for "uyen", "uyet"
    var finalDauMu = dauMu
    let nguyenAmLower = String(thanhPhanTieng.nguyenAm).lowercased()
    if dauMu == .khongMu, nguyenAmLower == "uye", !thanhPhanTieng.phuAmCuoi.isEmpty {
      finalDauMu = .muUp
    }

    // Auto-correct missing 'ă' for "ak" final consonant (chỉ áp địa danh d/đ/l: Đắk, Lắk).
    let phuAmDauLower = String(thanhPhanTieng.phuAmDau).lowercased()
    if dauMu == .khongMu, nguyenAmLower == "a",
       String(thanhPhanTieng.phuAmCuoi).lowercased() == "k",
       phuAmDauLower == "d" || phuAmDauLower == "l" {
      finalDauMu = .muNgua
    }

    let finalDauThanh = (dauThanh == .bang && !daGoPhimDauThanh)
      ? (thanhPhanTieng.uuTienDauThanh ?? dauThanh)
      : dauThanh

    return TiengVietTransformer.transform(
      thanhPhanTieng: thanhPhanTieng,
      dauThanh: finalDauThanh,
      dauMu: finalDauMu,
      gachD: gachD,
      kieuMoi: options.newStyleTonePlacement
    )
  }

  public var isBlank: Bool { chuKhongDau.isEmpty }

  public var needsRecovery: Bool {
    needsRecovery(options: .default)
  }

  public func needsRecovery(options: EngineOptions) -> Bool {
    let structural = TiengVietValidator.needsRecovery(
      thanhPhanTieng, dauMu: dauMu, dauThanh: dauThanh, options: options)
    if options.freeMarkModeEnabled {
      let notSingleSyllable = hasInternalCaseBoundary || !thanhPhanTieng.conLai.isEmpty
      if notSingleSyllable { return structural }
      return TiengVietValidator.viPhamThanhNhap(thanhPhanTieng, dauThanh: dauThanh)
    }
    return structural && !dangChoDauMuSauPhuAmCuoi(options: options)
  }

  /// Vần chỉ có thật khi mang dấu mũ (`ênh`, `êch`, `uân`, `uâng`, `uât`) mà phím mũ CHƯA tới:
  /// người gõ đặt mũ sau phụ âm cuối (`benhe` → `bênh`, VNI `benh6`, `khuanag` → `khuâng`).
  /// Không coi là recovery thì `WordBuffer` chưa khoá phím thô, phím mũ kế tiếp còn áp được —
  /// như móc/trăng vốn đã chạy vì `ung`, `on`, `an` là vần có thật.
  ///
  /// Chỉ nhận khi chữ đang hiện trùng phím thô (chưa thanh, chưa mũ/móc/trăng, không thanh
  /// tự sửa của parser) và là một âm tiết sạch, nên gõ tiếng Anh (`tech`, `Huang`) không lộ
  /// dấu lạ; phím thanh gõ tiếp trên vần chưa mũ (`techs`) vẫn recovery như cũ.
  private func dangChoDauMuSauPhuAmCuoi(options: EngineOptions) -> Bool {
    let thanhPhan = thanhPhanTieng
    guard dauMu == .khongMu, dauThanh == .bang,
          thanhPhan.uuTienDauThanh == nil,
          !thanhPhan.phuAmCuoi.isEmpty, thanhPhan.conLai.isEmpty,
          !hasInternalCaseBoundary
    else { return false }
    return !TiengVietValidator.needsRecovery(
      thanhPhan, dauMu: .muUp, dauThanh: .bang, options: options)
  }

  private var hasInternalCaseBoundary: Bool {
    var sawLower = false
    for ch in chuKhongDau {
      if ch.isLowercase { sawLower = true }
      else if ch.isUppercase && sawLower { return true }
    }
    return false
  }

  public var originalInput: String {
    String(chuKhongDau)
  }
}

// MARK: - State Mutations (trả về state mới)

extension TiengVietState {

  /// Sao chép state; tham số `nil` = giữ giá trị hiện tại. `cachedThanhPhan` luôn phải truyền rõ
  /// (`_cachedThanhPhan` cũ hoặc kết quả parse mới).
  private func copy(
    chuKhongDau: [Character]? = nil,
    dauThanh: DauThanh? = nil,
    dauMu: DauMu? = nil,
    gachD: Bool? = nil,
    daGoPhimDauThanh: Bool? = nil,
    viTriGoDauThanh: Int? = nil,
    viTriGoDauMu: Int? = nil,
    nguyenAmTuSinhTuW: Bool? = nil,
    cachedThanhPhan: ThanhPhanTieng?
  ) -> TiengVietState {
    TiengVietState(
      chuKhongDau: chuKhongDau ?? self.chuKhongDau,
      dauThanh: dauThanh ?? self.dauThanh,
      dauMu: dauMu ?? self.dauMu,
      gachD: gachD ?? self.gachD,
      daGoPhimDauThanh: daGoPhimDauThanh ?? self.daGoPhimDauThanh,
      viTriGoDauThanh: viTriGoDauThanh ?? self.viTriGoDauThanh,
      viTriGoDauMu: viTriGoDauMu ?? self.viTriGoDauMu,
      nguyenAmTuSinhTuW: nguyenAmTuSinhTuW ?? self.nguyenAmTuSinhTuW,
      cachedThanhPhan: cachedThanhPhan
    )
  }

  public func push(
    _ letter: Character,
    tuSinhTuW: Bool = false,
    options: EngineOptions = .default
  ) -> TiengVietState {
    let newChuKhongDau = chuKhongDau + [letter]
    return copy(
      chuKhongDau: newChuKhongDau,
      nguyenAmTuSinhTuW: tuSinhTuW,
      cachedThanhPhan: TiengVietParser.parse(
        newChuKhongDau,
        autoTypoCorrection: options.autoTypoCorrection,
        allowedZWJF: options.allowedZWJF,
        typingMethod: options.typingMethod
      )
    )
  }

  public func pop(options: EngineOptions = .default) -> TiengVietState {
    guard !chuKhongDau.isEmpty else { return self }

    let newChuKhongDau = Array(chuKhongDau.dropLast())
    let newThanhPhan = TiengVietParser.parse(
      newChuKhongDau,
      autoTypoCorrection: options.autoTypoCorrection,
      allowedZWJF: options.allowedZWJF,
      typingMethod: options.typingMethod
    )

    var newDauMu = dauMu
    var newDauThanh = dauThanh
    var newDaGoPhimDauThanh = daGoPhimDauThanh
    var newViTriGoDauThanh = min(viTriGoDauThanh, newChuKhongDau.count)
    var newViTriGoDauMu = min(viTriGoDauMu, newChuKhongDau.count)

    if newThanhPhan.nguyenAm.isEmpty {
      newDauMu = .khongMu
      newDauThanh = .bang
      newDaGoPhimDauThanh = false
      newViTriGoDauThanh = -1
      newViTriGoDauMu = -1
    }

    return copy(
      chuKhongDau: newChuKhongDau,
      dauThanh: newDauThanh,
      dauMu: newDauMu,
      daGoPhimDauThanh: newDaGoPhimDauThanh,
      viTriGoDauThanh: newViTriGoDauThanh,
      viTriGoDauMu: newViTriGoDauMu,
      nguyenAmTuSinhTuW: false,
      cachedThanhPhan: newThanhPhan
    )
  }

  public func withTone(_ tone: DauThanh) -> TiengVietState {
    copy(
      dauThanh: dauThanh == tone ? .bang : tone,
      daGoPhimDauThanh: true,
      viTriGoDauThanh: chuKhongDau.count,
      cachedThanhPhan: _cachedThanhPhan
    )
  }

  public func withMu(_ mu: DauMu) -> TiengVietState {
    let nextMu: DauMu = dauMu == mu ? .khongMu : mu
    return copy(
      dauMu: nextMu,
      viTriGoDauMu: nextMu == .khongMu ? -1 : chuKhongDau.count,
      cachedThanhPhan: _cachedThanhPhan
    )
  }

  public func withGachD() -> TiengVietState {
    copy(gachD: !gachD, cachedThanhPhan: _cachedThanhPhan)
  }

  /// Late D toggle: cho phép gõ phím gạch-d ("d" Telex / "9" VNI) ở cuối từ (`dinjhd` → `định`).
  public func tryLateDToggle(
    char: Character,
    triggerChars: Set<Character>,
    options: EngineOptions = .default
  ) -> TiengVietState? {
    guard options.autoTypoCorrection,
      chuKhongDau.count >= 2,
      let chuCaiDau = chuKhongDau.first,
      chuCaiDau == "d" || chuCaiDau == "D",
      !gachD,
      triggerChars.contains(char),
      thanhPhanTieng.conLai.isEmpty,
      !thanhPhanTieng.nguyenAm.isEmpty
    else { return nil }
    return withGachD()
  }

  /// Phím dấu móc gõ lần thứ hai trên cụm nguyên âm "uo" (Telex `dduwow`, VNI `d9u7o7ng2`).
  /// Chỉ giữ móc khi người gõ đã gõ thêm chữ sau lần đặt móc trước (`chuKhongDau.count > viTriGoDauMu`);
  /// nếu gõ đúp liên tiếp ở cùng vị trí (`tuoww`, `tuo77`) trả `nil` để huỷ dấu móc bình thường.
  public func giuMuMocTrenUO() -> TiengVietState? {
    guard dauMu == .muMoc,
          thanhPhanTieng.chuaNguyenAmUO,
          chuKhongDau.count > viTriGoDauMu
    else { return nil }
    return copy(viTriGoDauMu: chuKhongDau.count, cachedThanhPhan: _cachedThanhPhan)
  }
}
