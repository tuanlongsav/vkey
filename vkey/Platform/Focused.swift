//
//  Focused.swift
//
//

import AppKit
import ApplicationServices
import Foundation
import os
import VKeyCore

public struct Focused {
  /// Timeout mặc định TOÀN TIẾN TRÌNH cho mọi message AX (giây).
  ///
  /// ⚠️ ĐẶT TIMEOUT LÊN SYSTEM-WIDE ELEMENT LÀ ĐẶT MẶC ĐỊNH CHO CẢ TIẾN TRÌNH,
  /// không phải cho riêng element đó (theo tài liệu Apple). Trước đây có BỐN
  /// chỗ cùng gọi `AXUIElementSetMessagingTimeout` lên system-wide với hai giá
  /// trị khác nhau (0,05 và 0,1) từ hai thread (tap thread và
  /// `simulationQueue`), không chỗ nào khôi phục — nên timeout thực tế của MỌI
  /// truy vấn AX nhảy 0,05↔0,1 tuỳ đường nào chạy sau cùng. Nó không phải chi
  /// tiết vô hại: timeout điều khiển thẳng xác suất đọc hụt `kAXRole` trong
  /// `fieldKind(from:)`, tức xác suất `.windowField` ↔ `.unknown` lật trục
  /// NFC/NFD GIỮA MỘT TỪ (lỗi F1). Giờ mặc định được đặt đúng MỘT lần lúc
  /// launch, còn chỗ nào cần ngắn hơn thì mượn có thời hạn qua `withAXTimeout`.
  ///
  /// F4: 0,1 là ngân sách của các đường chạy NGOÀI tap thread —
  /// `EventSimulator.axFocusedElement` + `axDirectReplace` trên `simulationQueue`,
  /// và nhịp refresh trên `focusRefreshQueue`. Ở đó chờ lâu chỉ làm chậm chính
  /// nó, không đụng tới event tap. Đường chạy MỖI PHÍM trên tap thread thì mượn
  /// `hotPathAXTimeout` — xem constant ngay dưới.
  public static let defaultAXTimeout: Float = 0.1

  /// F4 — NGÂN SÁCH CỦA ĐƯỜNG NÓNG: mọi truy vấn AX chạy trên TAP THREAD.
  ///
  /// Event tap của vkey nằm trên main run loop, và macOS TẮT tap nào chẹn quá
  /// lâu. Bốn đường sau chạy trên đó, tần suất tới từng phím:
  ///   • `AXDirectInjector.focusedOverlayBundle()` — mỗi keyDown khi Smart Switch bật;
  ///   • `EventSimulator.overlaySearchIsFocused()` — mỗi lần gửi thay thế;
  ///   • `Focused.snapshot()` — MỖI keyDown (leo tới 25 cấp ⇒ tới ~50 message);
  ///   • `Focused.isSecureField()` — mỗi event khi secure input đang bật.
  /// Với chúng, 0,05 KHÔNG phải "tối ưu vi mô": nó là cận trên của thời gian
  /// chẹn tap, nhân với số message của lần leo cây.
  ///
  /// ⚠️ ĐỪNG "gom" hằng này về `defaultAXTimeout` cho gọn. Vòng trước đã gom
  /// (B1.2): bốn chỗ đặt timeout rời rạc được dọn thành một mặc định ổn định
  /// 0,1 + hai chỗ mượn 0,05 — sạch hơn thật, nhưng `snapshot()` và
  /// `isSecureField()` không nằm trong hai chỗ mượn đó, nên chúng bị NÂNG từ
  /// 0,05 (giá trị mà `focusedOverlayBundle()` vô tình chốt lại trong HEAD, vì
  /// nó chạy trước và không khôi phục) lên 0,1 — tức thời gian chẹn tap xấu
  /// nhất TĂNG GẤP ĐÔI ở đúng đường nóng. Hai hằng số vì có thật hai ngân sách.
  public static let hotPathAXTimeout: Float = 0.05

  /// Khoá bảo vệ cửa sổ mượn timeout toàn tiến trình (`withAXTimeout`) tránh
  /// hai thread cùng ghi/khôi phục `AXUIElementSetMessagingTimeout` trên
  /// system-wide element chồng lên nhau.
  private static let axTimeoutLock = NSLock()

  /// 1.9.0: timeout cho AX queries (giây). Gọi 1 lần lúc app launch để
  /// áp dụng global. Tránh AX call block quá lâu khi target app không
  /// responsive (vd app hang) → giảm risk macOS disable event tap.
  /// Áp dụng cho system-wide element nên cover tất cả AX query subsequent.
  public static func setupAXTimeout(_ timeoutSeconds: Float = defaultAXTimeout) {
    axTimeoutLock.lock()
    defer { axTimeoutLock.unlock() }
    let systemWide = AXUIElementCreateSystemWide()
    AXUIElementSetMessagingTimeout(systemWide, timeoutSeconds)
  }

  /// Chạy `body` với timeout AX ngắn hơn mặc định rồi TRẢ LẠI
  /// `defaultAXTimeout`. Dùng cho các truy vấn chạy trên tap thread: ở đó chờ
  /// lâu làm macOS disable event tap, nên chúng cần cận trên chặt hơn mặc định
  /// — truyền `hotPathAXTimeout`, đừng viết số rời tại chỗ gọi.
  ///
  /// Chỉ dùng khi thứ cần truy vấn CHÍNH LÀ system-wide element (hỏi "ai đang
  /// focus" thì không biết trước pid, nên không có element nào khác để hỏi).
  /// Truy vấn một element đã biết thì đặt timeout LÊN CHÍNH ELEMENT ĐÓ —
  /// element-scope không rò ra toàn tiến trình (xem `AXHelpers.focusedElement(ofPID:)`).
  public static func withAXTimeout<T>(_ timeoutSeconds: Float, _ body: () -> T) -> T {
    axTimeoutLock.lock()
    defer { axTimeoutLock.unlock() }
    let systemWide = AXUIElementCreateSystemWide()
    AXUIElementSetMessagingTimeout(systemWide, timeoutSeconds)
    defer { AXUIElementSetMessagingTimeout(systemWide, defaultAXTimeout) }
    return body()
  }

  public static func element() -> AXUIElement? {
    let systemWideElement = AXUIElementCreateSystemWide()
    return systemWideElement.getAttribute(property: kAXFocusedUIElementAttribute)
  }

  /// Lấy focused element với ngân sách chờ `timeout`.
  ///
  /// Khi `timeout == defaultAXTimeout` thì đọc qua mặc định toàn tiến trình đã
  /// đặt lúc launch — KHÔNG ghi đè global. Các ngân sách ngắn hơn (đường nóng)
  /// chỉ mượn global trong MỘT lời gọi `element()` rồi trả lại, thay vì bọc cả
  /// lần leo cây `fieldKind` (~50 message) trong cùng một cửa sổ process-wide.
  static func focusedElement(timeout: Float = defaultAXTimeout) -> AXUIElement? {
    if timeout == defaultAXTimeout {
      return element()
    }
    return withAXTimeout(timeout) { element() }
  }

  /// v3.9: phân loại ngữ cảnh của focused element (leo cây AX) để caller quyết
  /// định kiểu diff (NFC/NFD) và chiến lược gửi (synthetic vs axDirect).
  public enum FieldKind {
    /// Dưới `AXWebArea` — web content Chromium/Electron: lưu/xoá theo scalar
    /// → diff NFD synthetic.
    case webContent
    /// Trong hộp thoại modal native (`AXSheet` / cửa sổ subrole dialog) — vd
    /// `NSSavePanel`/`NSOpenPanel`: AppKit thật → diff NFC synthetic.
    case nativePanel
    /// Field thường trong cửa sổ chính (KHÔNG web area, KHÔNG dialog). Với app
    /// native = ô text bình thường; với app nhóm NFD (Chromium) đây là
    /// browser-chrome — vd THANH ĐỊA CHỈ (omnibox): field Chromium Views có
    /// inline autocomplete bôi đen → caller dùng diff NFC + chiến lược axDirect.
    case windowField
    /// Không xác định được (AX timeout / đứt chain / chạm trần) — giữ mặc định
    /// theo app.
    case unknown
  }

  /// Core leo cây AX từ `element` — tách ra để `snapshot()` tái dùng.
  /// Thứ tự kiểm tra QUAN TRỌNG: `AXWebArea` luôn là con của cửa sổ nên gặp
  /// TRƯỚC `AXWindow` → web content phân loại đúng trước khi chạm window.
  ///
  /// ⚠️ NHÁNH "ĐỌC HỤT `AXRole` → LEO PARENT" LÀ CÓ CHỦ Ý. ĐÃ THỬ SỬA, ĐÃ LÙI
  /// (v4.23/v4.24). ĐỌC HẾT TRƯỚC KHI ĐỘNG VÀO:
  ///
  /// (a) LỖI GỐC (F1, có thật, vẫn còn): hàm này chạy MỖI keyDown
  ///     (`AppState.syncFocusedContextForKeystroke`). Một hiccup AX giữa chừng
  ///     có thể đổi kết quả `.windowField` ↔ `.unknown`, mà hai giá trị đó nằm
  ///     hai bên trục NFC/NFD. Ký tự 1-3 của một từ phát theo trục A, ký tự 4
  ///     đếm backspace trên `lastTransformed` theo trục B → số backspace lệch →
  ///     ăn ngược vào chữ đã gõ (lớp lỗi v4.14 "đếm một đằng, phát một nẻo").
  /// (b) ĐÃ VÁ THẾ NÀO: (1) phân biệt `AXError` "app trả lời nhưng không có
  ///     role" với "gọi AX hụt hẳn", đọc hụt thì BỎ CUỘC SỚM trả `.unknown`;
  ///     rồi (2) đổi thành vẫn leo parent nhưng kèm cờ `fieldKindIsReliable`,
  ///     và cho `AppState.adoptFieldKind` đóng băng phân loại suốt một từ.
  /// (c) HỒI QUY ĐẺ RA:
  ///     • Cách (1) làm thanh địa chỉ Chrome MẤT `.axDirect`:
  ///       `focusedFieldIsBrowserChrome()` đòi `.windowField`, mà chỉ cần một
  ///       lần đọc hụt ở node trong cùng là ra `.unknown` → omnibox rơi về
  ///       synthetic backspace, dựng lại đúng lỗi "trường" → "truường". Và nó
  ///       VẪN lật trục giữa từ, chỉ đổi chiều (đọc được = `.windowField`/NFC,
  ///       hiccup = `.unknown`/NFD).
  ///     • Cách (2) so app bằng bundle id THÔ, trong khi AX nhảy qua lại giữa
  ///       app cha và tiến trình phụ của nó (hộp thoại Lưu của app sandbox,
  ///       helper của Chromium) — nên chốt đóng băng tự mở lại gần như mỗi
  ///       phím, tức tốn thêm một tầng trạng thái mà không chặn được gì.
  /// (d) QUYẾT ĐỊNH: giữ hành vi HEAD — đọc hụt thì leo parent, không có cờ tin
  ///     cậy, không đóng băng. F1 vẫn còn nhưng cần đúng một hiccup AX rơi vào
  ///     đúng giữa một từ; hai bản vá kia hỏng thường trực ở omnibox. Muốn vá
  ///     lại thì chốt phải đặt ở chỗ ĐẾM backspace (bất biến "dạng emit == dạng
  ///     đếm" của v4.15), không phải ở chỗ ĐO field, và phải nhận diện app theo
  ///     `AppCompatibilityRegistry.canonicalAppBundle` chứ không so bundle id thô.
  ///
  /// (e) LẦN THỬ THỨ BA, CŨNG ĐÃ LÙI (đợt T3). Lần này chốt đặt đúng chỗ mục (d)
  ///     yêu cầu — ở tầng ĐẾM (`InputProcessor.EmitPlan`, khoá theo vòng đời
  ///     của TỪ) — và hàm này chỉ đổi kiểu trả về thành `FieldKind?` để "đo
  ///     hụt" khác với "`.unknown`". Cả hai đã lùi. Lý do KHÔNG phải lỗi cài
  ///     đặt mà là TIỀN ĐỀ SAI, và nó nằm ngay trong cách vkey đo:
  ///     • Phép đo TỆ NHẤT — phím ĐẦU của từ, ngay sau click/⌘S khi AX còn
  ///       thấy focus CŨ — lại là phép đo KHÔNG CÓ HẬU QUẢ ở HEAD: phím 1 luôn
  ///       cho `lastTransformed == ""` ⇒ `bs == 0`, chỉ chèn một ký tự ASCII,
  ///       trục không quan sát được. Phép đo THẬT SỰ có hậu quả là phím đầu
  ///       tiên sinh dấu (thường phím 3–5, tức 200–500ms sau khi focus đổi) —
  ///       lúc AX đã lắng. Chốt theo từ lấy đúng phép đo tệ nhất rồi dán nó lên
  ///       cả từ.
  ///     • Trục sai KHÔNG đối xứng. Chốt nhầm NFC trong ô Blink là vô hại (NFC
  ///       thì 1 grapheme đúng bằng 1 scalar — đã đo, xem Tools/probe/README.md);
  ///       chốt nhầm NFD trong ô AppKit thì hỏng CÂM: gõ `Nooij` ra `Ṇ̂i`.
  ///     • Trong ca ⌘S mở hộp thoại Lưu của app Electron, HEAD TỰ HỘI TỤ VỀ
  ///       ĐÚNG (chiều lật NFD→NFC là chiều lành), còn chốt thì đóng băng cái
  ///       sai cho trọn từ.
  ///     ⇒ Đổi một lỗi ngẫu nhiên hiếm lấy một lỗi hệ thống trong thao tác hằng
  ///     ngày. Không đáng. Hàm này vì thế trả `FieldKind` KHÔNG-Optional như
  ///     HEAD: đo hụt ⇒ `.unknown`.
  /// (f) ĐIỀU KIỆN TIÊN QUYẾT NẾU AI ĐÓ MUỐN THỬ LẠI: phải ĐO TRƯỚC bằng
  ///     `Tools/probe`, đừng suy luận — (i) trục có THẬT SỰ lật giữa một từ
  ///     không, và tần suất bao nhiêu; (ii) sau click/⌘S thì bao lâu AX mới báo
  ///     đúng ô. Không có hai con số đó thì mọi hàng rào chỉ là phỏng đoán.
  /// (g) SỐ ĐẦU TIÊN CHO (f)(i) (GĐ3, 2026-12-11, `HotPathMeter`): ~5.600 keyDown robot
  ///     gõ ở 7 ô, phân loại ô đổi giữa từ 0–4 lần mỗi ô, trục lật 0 lần (1 lần ở loạt thử
  ///     đầu). (f)(ii) vẫn chưa đo. Đệm theo phần tử (`fieldKindCache` bên dưới) không
  ///     đổi điều gì ở trên: mỗi phím vẫn hỏi phần tử focus, khác phần tử là leo lại.
  private static func fieldKind(from element: AXUIElement, timeout: Float) -> FieldKind {
    fieldKindWalk(from: element, timeout: timeout).kind
  }

  /// Như `fieldKind(from:)`, kèm cờ `complete`: mọi node trên đường leo đều đọc
  /// được `AXRole` và kết quả không phải `.unknown`. Cờ này CHỈ quyết định có được
  /// vào đệm theo phần tử (`fieldKindCache`) hay không — kết quả trả cho người gọi
  /// y như HEAD (mục (d), (e): đọc hụt vẫn leo parent, không cờ tin cậy ở ngoài).
  private static func fieldKindWalk(
    from element: AXUIElement, timeout: Float
  ) -> (kind: FieldKind, complete: Bool) {
    var current: AXUIElement? = element
    var depth = 0
    var missedRole = false
    // Trần 25 cấp: vòng lặp luôn có cận trên để không treo trên cây bệnh/đệ quy.
    while let el = current, depth < 25 {
      AXUIElementSetMessagingTimeout(el, timeout)
      guard let role: String = el.getAttribute(property: kAXRoleAttribute) else {
        // Role không đọc được ở node này (AX timeout/lỗi) — leo parent thay vì
        // bỏ cuộc sớm (sheet/dialog có thể nằm sâu hơn node lỗi).
        missedRole = true
        current = el.getAttribute(property: kAXParentAttribute)
        depth += 1
        continue
      }
      if role == "AXWebArea" { return (.webContent, !missedRole) }
      if role == "AXSheet" { return (.nativePanel, !missedRole) }
      if role == "AXWindow" {
        let subrole: String? = el.getAttribute(property: kAXSubroleAttribute)
        if subrole == "AXDialog" || subrole == "AXSystemDialog" { return (.nativePanel, !missedRole) }
        // Subrole đọc hụt (AX timeout) thì không biết đây có phải dialog không: vẫn trả
        // `.windowField` như HEAD cho phím này, nhưng không cho vào đệm — một lần hụt
        // không được dán sang các phím sau (điều (a) ở `fieldKind`).
        return (.windowField, !missedRole && subrole != nil)
      }
      if role == "AXApplication" { return (.windowField, !missedRole) }
      current = el.getAttribute(property: kAXParentAttribute)
      depth += 1
    }
    return (.unknown, false)
  }

  /// GĐ3 (12/2026): đệm kết quả leo cây theo DANH TÍNH phần tử focus.
  ///
  /// Đo trên máy (Tools/probe/README.md, mục "GĐ3"): chụp focus đồng bộ mỗi keyDown
  /// tốn ~8 message AX và chẹn tap hàng mili giây, vì app đích trả lời AX trên chính
  /// main thread đang bận vẽ phím trước. Phần tử focus giữa hai phím của một từ gần
  /// như luôn là MỘT phần tử, và tổ tiên của nó (web area / sheet / cửa sổ) không đổi
  /// khi phần tử còn nguyên — nên leo lại cây mỗi phím là đo lại cùng một thứ.
  ///
  /// Đây KHÔNG phải chốt trục theo từ (mục (b), (e) đã lùi): không có trạng thái theo
  /// từ, mỗi phím vẫn hỏi AX phần tử đang focus. Khác phần tử (CFEqual so pid + id
  /// phần tử của app đích) là leo lại ngay, nên chuyển ô / mở hộp thoại Lưu vẫn hội tụ
  /// đúng như HEAD. Chỉ lần leo TRỌN VẸN mới vào đệm (mục (a): hiccup giữa chừng không
  /// được dán lên các phím sau). Đệm sống `fieldKindCacheTTL`, và bị xoá mỗi khi
  /// `FocusContextTracker.refreshAsync` chạy (click, Tab/Return/Esc/mũi tên, phím ⌘).
  struct ElementTTLCache<Element, Value> {
    struct Entry {
      let element: Element
      let value: Value
      let storedAt: UInt64
    }
    private(set) var entry: Entry?
    let ttlNanoseconds: UInt64

    init(ttlNanoseconds: UInt64) { self.ttlNanoseconds = ttlNanoseconds }

    func lookup(_ element: Element, now: UInt64, same: (Element, Element) -> Bool) -> Value? {
      guard let entry, now &- entry.storedAt < ttlNanoseconds, same(entry.element, element) else {
        return nil
      }
      return entry.value
    }

    mutating func store(_ element: Element, _ value: Value, now: UInt64) {
      entry = Entry(element: element, value: value, storedAt: now)
    }

    mutating func clear() { entry = nil }
  }

  static let fieldKindCacheTTL: UInt64 = 2_000_000_000

  /// Tap thread (snapshot mỗi phím) và `focusRefresh` queue cùng đọc/ghi.
  private static let fieldKindCache = OSAllocatedUnfairLock(
    uncheckedState: ElementTTLCache<AXUIElement, FocusSnapshot>(ttlNanoseconds: fieldKindCacheTTL))

  public static func invalidateFieldKindCache() {
    fieldKindCache.withLock { $0.clear() }
  }

  /// v3.7: ảnh chụp trạng thái focused element trong MỘT lần fetch system-wide.
  /// Trước đây `performFocusedElementRefresh` gọi 3 hàm riêng, mỗi hàm tự
  /// `Focused.element()` → 3 round-trip AX. Gộp còn 1 fetch + 1 lần leo cây.
  ///
  /// `isComboOrSearch` đã gỡ khỏi struct này: nó tốn một lần đọc `kAXRole`
  /// RIÊNG trên focused element — trùng đúng thuộc tính mà `fieldKind(from:)`
  /// đọc ngay sau đó ở node đầu vòng lặp — và giá trị đó không còn ai dùng
  /// (chuỗi `AppState.currentFocusedElementIsSearchOrCombo` →
  /// `InputProcessor.isSearchOrComboFocused` chết từ khi v4.23 gỡ
  /// `isFixAutocompleteApp()`). Vì `snapshot()` chạy MỖI keyDown trên tap
  /// thread, đó là một round-trip AX mỗi phím trả về giá trị bị vứt.
  ///
  /// ĐÃ LÙI: `fieldKind` từng là `FieldKind?` để phân biệt "đo hụt" với
  /// `.unknown`, phục vụ quy tắc sticky-on-miss ở `AppState`. Cả cụm đó lùi
  /// cùng chốt trục theo từ — xem `fieldKind(from:)` mục (e). Đo hụt lại là
  /// `.unknown` như HEAD.
  public struct FocusSnapshot {
    public let bundleId: String?
    public let fieldKind: FieldKind
  }

  /// - Parameter timeout: ngân sách chờ cho MỌI message AX của lần chụp này.
  ///   Mặc định là `hotPathAXTimeout` vì người gọi đông nhất —
  ///   `AppState.syncFocusedContextForKeystroke` qua `EventHook` — chạy ĐỒNG BỘ
  ///   TRÊN TAP THREAD, và một lần chụp là tới ~50 message AX (leo tối đa 25
  ///   cấp, mỗi cấp đọc role + parent). Người gọi chạy trên queue nền
  ///   (`AppState.performFocusedElementRefresh`) truyền `defaultAXTimeout`:
  ///   ở đó chẹn lâu không đụng tap, mà nhịp trễ 0,5s ấy tồn tại CHÍNH LÀ để
  ///   bắt hộp thoại native xuất hiện muộn — cắt ngân sách của nó là cắt đúng
  ///   thứ nó sinh ra để làm.
  public static func snapshot(timeout: Float = hotPathAXTimeout) -> FocusSnapshot {
    guard let element = focusedElement(timeout: timeout) else {
      return FocusSnapshot(bundleId: nil, fieldKind: .unknown)
    }
    let now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
    if let cached = fieldKindCache.withLock({
      $0.lookup(element, now: now, same: { CFEqual($0, $1) })
    }) {
      return cached
    }
    AXUIElementSetMessagingTimeout(element, timeout)
    let bundleId = element.bundleIdentifier()
    let walk = Focused.fieldKindWalk(from: element, timeout: timeout)
    let snap = FocusSnapshot(bundleId: bundleId, fieldKind: walk.kind)
    if walk.complete, bundleId != nil {
      fieldKindCache.withLock { $0.store(element, snap, now: now) }
    }
    return snap
  }

  /// Whether the currently focused UI element (in the frontmost app) is a
  /// secure/password text field. Used to decide whether system-wide secure
  /// input actually belongs to the foreground app — `CGSIsSecureEventInputSet`
  /// is global and stays on while a *background* app holds a focused password
  /// field, which would otherwise keep vkey stuck in private mode after the
  /// user switches away.
  /// Ô đang focus là gì, xét riêng cho câu hỏi "đây có phải chỗ nhập mật khẩu".
  public enum SecureFieldState {
    /// AX báo đây là ô mật khẩu (`AXSecureTextField`).
    case secure
    /// AX trả lời được và đây là một ô nhập chữ THƯỜNG — bằng chứng dương rằng
    /// người dùng không đứng ở ô mật khẩu.
    case plainText
    /// Không biết: AX không trả lời (timeout, app treo) hoặc phần tử không phải
    /// ô nhập chữ chuẩn (giao diện tự vẽ, có thể là ô mật khẩu không lộ subrole).
    case unknown
  }

  /// Role của ô nhập chữ chuẩn. Phần tử ngoài danh sách này bị coi là `unknown`
  /// chứ không phải `plainText`: một ô mật khẩu tự vẽ thường lộ ra dưới role
  /// chung chung (`AXGroup`, `AXUnknown`), và "không biết" phải rơi về phía an
  /// toàn là không bỏ dấu.
  static let plainTextRoles: Set<String> = AXHelpers.editableTextRoles

  /// Lõi thuần của `secureFieldState()`.
  static func classifySecureField(subrole: String?, role: String?) -> SecureFieldState {
    if subrole == (kAXSecureTextFieldSubrole as String) { return .secure }
    guard let role else { return .unknown }
    return plainTextRoles.contains(role) ? .plainText : .unknown
  }

  /// F4: chạy trên TAP THREAD mỗi event trong lúc secure input đang bật (và ở
  /// nhịp watchdog 2 giây) — ngân sách đường nóng, tối đa hai message AX.
  public static func secureFieldState() -> SecureFieldState {
    guard let element = focusedElement(timeout: hotPathAXTimeout) else { return .unknown }
    AXUIElementSetMessagingTimeout(element, hotPathAXTimeout)
    let subrole: String? = element.getAttribute(property: kAXSubroleAttribute)
    if subrole == (kAXSecureTextFieldSubrole as String) { return .secure }
    return classifySecureField(
      subrole: subrole, role: element.getAttribute(property: kAXRoleAttribute))
  }

  /// Ô đang focus có vùng bôi đen không (độ dài > 0). Dùng cho Backspace
  /// trong ô có gợi ý tự điền (omnibox Chrome, Spotlight): phím xoá thật chỉ xoá
  /// phần gợi ý, không xoá chữ đã gõ. Không đọc được thì trả false (giữ hành vi
  /// cũ).
  ///
  /// F4: chạy trên TAP THREAD, chỉ khi bấm Backspace trong ô đi `.axDirect`,
  /// nên dùng ngân sách đường nóng.
  public static func focusedTextHasSelection() -> Bool {
    guard let el = focusedElement(timeout: hotPathAXTimeout) else { return false }
    AXUIElementSetMessagingTimeout(el, hotPathAXTimeout)
    guard let sel = el.selectedTextRange() else { return false }
    return sel.length > 0
  }
}
