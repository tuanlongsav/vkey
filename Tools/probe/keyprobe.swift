// keyprobe — công cụ ĐO cho tầng gửi phím của vkey. KHÔNG phải mã sản phẩm.
//
// Vì sao cần: ba lỗi tầng transport (T1 đổi app giữa từ, T2 thứ tự phím,
// T3 trục NFC/NFD lật giữa từ) đã bị vá hỏng hai lần, và cả hai lần đều vì
// SỬA TRƯỚC KHI ĐO. Công cụ này làm phép đo rẻ đi tới mức không còn cớ bỏ qua.
//
// Hai điều kiện PHẢI đủ cả hai để vkey thật sự thấy phím của công cụ này:
//   1. `CGEventSource(stateID: .hidSystemState)` cho `eventSourceStateID == 1`,
//      tức event đi qua được bộ lọc self-event của vkey (`EventHook.swift`: bỏ
//      qua mọi event có stateID != 1). `.privateState` cho một ID cấp động,
//      `.combinedSessionState` cho 0 — cả hai đều bị vkey bỏ qua.
//   2. `post(tap: .cghidEventTap)`. vkey đặt tap ở session tap, và event post
//      vào một điểm được chèn ngay SAU các tap ở điểm đó: post vào session tap
//      thì vkey không thấy gì, công cụ chỉ đo chính app đích. Thiếu điều kiện
//      này thì mọi phép đo "gõ thử" đều xanh một cách vô nghĩa — đúng chỗ
//      v4.32 lọt lưới (xem README, mục mã phím của event chỉ mang Unicode).
//
// Build:  swiftc -O Tools/probe/keyprobe.swift -o /tmp/keyprobe
// Chạy:   /tmp/keyprobe help

import ApplicationServices
import AppKit
import Foundation

// MARK: - Bàn phím US: ký tự -> virtual keycode

let keyCodes: [Character: CGKeyCode] = [
  "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9,
  "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19,
  "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28,
  "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "l": 37, "j": 38,
  "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43, "/": 44, "n": 45, "m": 46, ".": 47,
  "`": 50,
]
let kReturn: CGKeyCode = 36
let kTab: CGKeyCode = 48
let kSpace: CGKeyCode = 49
let kDelete: CGKeyCode = 51  // Backspace (xoá lùi), KHÔNG phải forward delete

// MARK: - An toàn

/// Công cụ này bắn phím vào BẤT KỲ thứ gì đang focus. Trong terminal đang chạy
/// vim/less ở normal mode, một ký tự lạc là một LỆNH — có thể xoá dòng, ghi file,
/// thoát không lưu. Chặn cứng, không có cờ để bỏ qua.
let bannedPrefixes = [
  "com.apple.Terminal", "com.googlecode.iterm2", "net.kovidgoyal.kitty",
  "com.mitchellh.ghostty", "dev.warp.Warp", "co.zeit.hyper", "org.tabby",
  "io.alacritty", "org.alacritty", "com.github.wez.wezterm", "com.raphaelamorim.rio",
  "com.termius", "com.apple.Console",
]

func frontmostBundleId() -> String? {
  NSWorkspace.shared.frontmostApplication?.bundleIdentifier
}

func assertSafeTarget() {
  guard let bid = frontmostBundleId() else {
    fail("Không xác định được app đang focus. Dừng cho chắc.")
  }
  for p in bannedPrefixes where bid.hasPrefix(p) {
    fail("""
      TỪ CHỐI: app đang focus là \(bid) — một terminal.
      Gõ thử vào terminal có thể chạy nhầm lệnh (vim normal mode, shell prompt).
      Chuyển focus sang ô nhập cần đo rồi chạy lại.
      """)
  }
}

func fail(_ msg: String) -> Never {
  FileHandle.standardError.write(("keyprobe: " + msg + "\n").data(using: .utf8)!)
  exit(2)
}

// MARK: - Bắn phím

/// Nguồn event DUY NHẤT dùng được: chỉ `.hidSystemState` mới cho stateID == 1.
func makeSource() -> CGEventSource {
  guard let src = CGEventSource(stateID: .hidSystemState) else {
    fail("Không tạo được CGEventSource(.hidSystemState).")
  }
  // Kiểm trên chính EVENT, không trên source: `eventSourceStateID` là trường của
  // CGEvent, và đó đúng là trường mà bộ lọc self-event của vkey đọc.
  guard let probe = CGEvent(keyboardEventSource: src, virtualKey: kSpace, keyDown: true) else {
    fail("Không tạo được CGEvent thử từ source.")
  }
  let sid = probe.getIntegerValueField(.eventSourceStateID)
  if sid != 1 {
    fail("""
      Event từ source này mang stateID=\(sid), không phải 1 — vkey sẽ BỎ QUA nó
      và phép đo trở thành vô nghĩa (đo bàn phím trần, không có vkey ở giữa).
      """)
  }
  return src
}

/// PID app đích của lệnh đang chạy (`--pid`). Khi có, MỖI phím kiểm lại app đang trước:
/// 2026-12-11 một lượt đo Plume đọc lại ra chữ của Terminal — người dùng bấm sang Terminal
/// giữa lượt, phím của lượt đó và các Backspace dọn ô đã vào ô lệnh ở đó. Kiểm trước mỗi
/// lượt là không đủ.
var targetPID: pid_t?

func tap(_ code: CGKeyCode, shift: Bool = false, source: CGEventSource, delayMs: UInt32) {
  if let targetPID { assertFrontmostPID(targetPID) }
  guard let down = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true),
    let up = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: false)
  else { fail("Không tạo được CGEvent cho keycode \(code).") }
  if shift {
    down.flags = .maskShift
    up.flags = .maskShift
  }
  // `.cghidEventTap`, KHÔNG phải `.cgSessionEventTap`: vkey đặt tap của nó ở
  // session tap (`EventHook.setupEventTap`), và event post VÀO một điểm thì
  // được chèn ngay sau các tap ở điểm đó — post vào session tap nghĩa là vkey
  // không bao giờ thấy phím, công cụ chỉ đo chính TextEdit. Đo 09/10/2026: gõ
  // "tieengs vieetj" qua session tap ra "tieengs vieetj"; qua HID tap ra
  // "tiếng việt". Đây là lý do v4.32 làm vỡ đường gõ mà robot gõ không kêu.
  down.post(tap: .cghidEventTap)
  up.post(tap: .cghidEventTap)
  usleep(delayMs * 1000)
}

/// Gõ một chuỗi ký tự. Chữ hoa được gửi kèm Shift đúng như người gõ.
func typeString(_ s: String, source: CGEventSource, delayMs: UInt32) {
  for ch in s {
    if ch == " " { tap(kSpace, source: source, delayMs: delayMs); continue }
    if ch == "\n" { tap(kReturn, source: source, delayMs: delayMs); continue }
    if ch == "\t" { tap(kTab, source: source, delayMs: delayMs); continue }
    // "⌫" trong --text = một phím Backspace (đo ⌫ giữa từ: `chuws⌫s` → "chứ").
    if ch == "⌫" { tap(kDelete, source: source, delayMs: delayMs); continue }
    let lower = Character(ch.lowercased())
    guard let code = keyCodes[lower] else {
      fail("Chưa map keycode cho ký tự '\(ch)'. Thêm vào bảng keyCodes.")
    }
    tap(code, shift: ch.isUppercase, source: source, delayMs: delayMs)
  }
}

func backspace(_ n: Int, source: CGEventSource, delayMs: UInt32) {
  for _ in 0..<n { tap(kDelete, source: source, delayMs: delayMs) }
}

// MARK: - Đọc ngược bằng Accessibility

func axFocusedElement() -> AXUIElement? {
  let sw = AXUIElementCreateSystemWide()
  AXUIElementSetMessagingTimeout(sw, 1.0)
  var ref: CFTypeRef?
  if AXUIElementCopyAttributeValue(sw, kAXFocusedUIElementAttribute as CFString, &ref) == .success,
    let r = ref, CFGetTypeID(r) == AXUIElementGetTypeID()
  {
    return (r as! AXUIElement)
  }
  // Zalo (Electron) không trả phần tử focus cho system-wide, chỉ cho phần tử app.
  guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
  let app = AXUIElementCreateApplication(pid)
  AXUIElementSetMessagingTimeout(app, 1.0)
  ref = nil
  guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &ref) == .success,
    let r = ref, CFGetTypeID(r) == AXUIElementGetTypeID()
  else { return nil }
  return (r as! AXUIElement)
}

func axString(_ el: AXUIElement, _ attr: String) -> String? {
  var ref: CFTypeRef?
  guard AXUIElementCopyAttributeValue(el, attr as CFString, &ref) == .success else { return nil }
  return ref as? String
}

/// In ra dạng CHẨN ĐOÁN ĐƯỢC: vừa scalar (phân biệt NFC/NFD) vừa số UTF-16 unit
/// (thứ mà `String ==` của Swift KHÔNG phân biệt, vì nó so theo tương đương
/// chuẩn tắc — "ề" dạng NFC == "ề" dạng NFD trả về true).
func describe(_ s: String) -> String {
  let scalars = s.unicodeScalars.map { String(format: "U+%04X", $0.value) }.joined(separator: " ")
  return """
      text      : "\(s)"
      scalars   : [\(scalars)]  (\(s.unicodeScalars.count) scalar)
      graphemes : \(s.count)
      utf16     : \(s.utf16.count)
    """
}

/// Chữ gợi ý mà ô trống trả làm AXValue (đặt từ `--guard`): đọc ra thì coi là rỗng.
var emptyFieldText: String?

/// AX của Zalo có lúc trả phần tử focus rỗng vài trăm ms sau một lần thay chữ: đọc lại
/// tới ~1 s trước khi coi là không đọc được.
func readFocusedValue() -> String? {
  for attempt in 0..<5 {
    if let v = readFocusedValueOnce() { return v }
    if attempt < 4 { usleep(250_000) }
  }
  return nil
}

func readFocusedValueOnce() -> String? {
  guard let el = axFocusedElement() else { return nil }
  let v = axString(el, kAXValueAttribute as String)
  if let v, let e = emptyFieldText, v.trimmingCharacters(in: .whitespacesAndNewlines) == e { return "" }
  // Ô trống của Zalo trả chữ gợi ý làm AXValue — coi là rỗng.
  if let v, let ph = axString(el, kAXPlaceholderValueAttribute as String), !ph.isEmpty,
    v.trimmingCharacters(in: .whitespacesAndNewlines) == ph.trimmingCharacters(in: .whitespacesAndNewlines)
  {
    return ""
  }
  return v
}

func countdown(_ seconds: Int) {
  guard seconds > 0 else { return }
  for i in stride(from: seconds, to: 0, by: -1) {
    print("  … \(i)s — hãy đưa con trỏ vào ô cần đo", terminator: "\r")
    fflush(stdout)
    sleep(1)
  }
  print("  … bắt đầu                                   ")
}

// MARK: - Lệnh

func cmdFocus() {
  let bid = frontmostBundleId() ?? "(không rõ)"
  print("frontmost : \(bid)")
  guard let el = axFocusedElement() else {
    print("AX focused: (không đọc được — app có thể không phơi AX)")
    return
  }
  print("AX role   : \(axString(el, kAXRoleAttribute as String) ?? "(không đọc được)")")
  print("AX subrole: \(axString(el, kAXSubroleAttribute as String) ?? "-")")
  if let v = axString(el, kAXValueAttribute as String) {
    print("AX value  :")
    print(describe(v))
  } else {
    print("AX value  : (không đọc được)")
  }
}

/// PHÉP ĐO T4 — câu hỏi treo từ lâu: ô nhập nền Chromium xoá backspace theo
/// SCALAR hay theo GRAPHEME? Trục NFC/NFD cho Zalo/Messenger/Chrome web content
/// đang là GIẢ ĐỊNH dựa trên câu trả lời này.
///
/// Cách đo: để vkey tự dựng "ề" (gõ `eef` telex), đọc trạng thái, gửi ĐÚNG MỘT
/// backspace, đọc lại. Đo theo HÀNH VI (còn lại gì) chứ không theo biểu diễn
/// (chuỗi trông thế nào) — vì AX có thể chuẩn hoá trên đường ra, làm phép đo
/// theo biểu diễn nói dối.
func cmdMeasureT4(delayMs: UInt32, wait: Int) {
  assertSafeTarget()
  let bid = frontmostBundleId() ?? "?"
  print("=== ĐO T4: đơn vị xoá của ô nhập ===")
  print("app đích  : \(bid)")
  print("cách đo   : gõ `eef` (telex → ề), gửi 1 Backspace, xem còn lại gì")
  print("YÊU CẦU   : vkey phải ĐANG BẬT và ở chế độ tiếng Việt, kiểu Telex.")
  print("")
  countdown(wait)

  let src = makeSource()

  let before = readFocusedValue()
  if let b = before, !b.isEmpty {
    print("⚠️  Ô không rỗng trước khi đo — kết quả có thể lẫn. Nội dung hiện có:")
    print(describe(b))
    print("")
  }

  typeString("eef", source: src, delayMs: delayMs)
  usleep(300_000)
  guard let afterType = readFocusedValue() else {
    print("KHÔNG ĐỌC ĐƯỢC AXValue sau khi gõ.")
    print("→ App này không phơi giá trị ô nhập qua AX (Chrome web content là ca đã biết).")
    print("→ Dùng Tools/probe/probe.html + đọc bằng JS trong console thay cho đường này.")
    return
  }
  print("SAU KHI GÕ `eef`:")
  print(describe(afterType))

  // Nếu vkey không chạy hoặc không ở chế độ VI thì sẽ ra "eef" thay vì "ề".
  let typed = afterType.hasPrefix(before ?? "") ? String(afterType.dropFirst((before ?? "").count)) : afterType
  if !typed.contains("ề") {
    print("")
    print("⚠️  Không thấy chữ 'ề'. Nhiều khả năng vkey đang TẮT, đang ở chế độ EN,")
    print("    hoặc kiểu gõ không phải Telex. Sửa rồi đo lại — số đo hiện tại vô nghĩa.")
    return
  }

  backspace(1, source: src, delayMs: delayMs)
  usleep(300_000)
  guard let afterBS = readFocusedValue() else {
    print("KHÔNG ĐỌC ĐƯỢC AXValue sau backspace.")
    return
  }
  print("")
  print("SAU 1 BACKSPACE:")
  print(describe(afterBS))

  // Phán quyết theo hành vi.
  let base = before ?? ""
  let tail = afterBS.hasPrefix(base) ? String(afterBS.dropFirst(base.count)) : afterBS
  print("")
  print("=== PHÁN QUYẾT ===")
  if tail.isEmpty {
    print("XOÁ THEO GRAPHEME — một Backspace ăn trọn cụm 'ề'.")
    print("→ Trục NFC là đúng cho ô nhập này.")
  } else if tail.unicodeScalars.count >= 1 && !tail.contains("ề") {
    print("XOÁ THEO SCALAR — một Backspace chỉ bóc một scalar, còn lại:")
    print(describe(tail))
    print("→ Trục NFD là đúng cho ô nhập này.")
  } else if tail.contains("ề") {
    print("KHÔNG ĐỔI — ô nhập NUỐT LUÔN synthetic backspace.")
    print("→ Đây là khả năng thứ BA, và nếu đúng thì cả cuộc tranh cãi NFC/NFD là")
    print("  lạc đề: lỗi 'gửi'→'ửi' không phải lỗi trục mà là lỗi backspace bị nuốt,")
    print("  và cách vá đúng là đổi CHIẾN LƯỢC GỬI (axDirect) chứ không phải đổi cách đếm.")
  } else {
    print("KHÔNG PHÂN LOẠI ĐƯỢC. Còn lại:")
    print(describe(tail))
  }
}

/// Đếm số backspace cần để xoá sạch một cụm — chặt chẽ hơn cmdMeasureT4 một bậc
/// vì nó không phụ thuộc việc đọc đúng phần đuôi.
func cmdCountBackspaces(delayMs: UInt32, wait: Int, maxBS: Int) {
  assertSafeTarget()
  print("=== ĐẾM BACKSPACE: cần mấy phím để xoá hết 'ề' ===")
  print("app đích  : \(frontmostBundleId() ?? "?")")
  countdown(wait)

  let src = makeSource()
  let base = readFocusedValue() ?? ""
  typeString("eef", source: src, delayMs: delayMs)
  usleep(300_000)
  guard let afterType = readFocusedValue(), afterType != base else {
    print("Không đọc được thay đổi qua AX — dùng probe.html cho app này.")
    return
  }
  print("sau khi gõ: \(afterType.unicodeScalars.count) scalar / \(afterType.count) grapheme")

  for n in 1...maxBS {
    backspace(1, source: src, delayMs: delayMs)
    usleep(250_000)
    let now = readFocusedValue() ?? ""
    print("  backspace #\(n) → \(now.unicodeScalars.count) scalar / \(now.count) grapheme")
    if now == base {
      print("")
      print("=== PHÁN QUYẾT ===")
      print("Cần \(n) backspace để xoá 'ề'.")
      if n == 1 {
        print("→ XOÁ THEO GRAPHEME. Trục NFC đúng cho ô này.")
      } else {
        print("→ XOÁ THEO SCALAR (\(n) scalar). Trục NFD đúng cho ô này.")
      }
      return
    }
  }
  print("")
  print("Sau \(maxBS) backspace vẫn chưa về trạng thái ban đầu — ô có thể đang nuốt backspace.")
}

// MARK: - Đọc ngược bằng CDP (Chrome hồ sơ tạm + probe.html)

/// Shell KHÔNG đọc được AX (README, cạm bẫy 1), nên phép đo trên Blink đọc ô bằng JS
/// qua `cdp.mjs`. Đường dẫn script lấy từ `--cdp` (mặc định: cạnh thư mục làm việc).
struct CDPField {
  let script: String
  let fieldId: String

  func eval(_ expr: String) -> String? {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    p.arguments = ["node", script, expr]
    let out = Pipe()
    p.standardOutput = out
    p.standardError = FileHandle.nullDevice
    do { try p.run() } catch { return nil }
    p.waitUntilExit()
    guard p.terminationStatus == 0 else { return nil }
    let data = out.fileHandleForReading.readDataToEndOfFile()
    var s = String(decoding: data, as: UTF8.self)
    if s.hasSuffix("\n") { s.removeLast() }
    return s
  }

  /// `value` cho input/textarea, `innerText` cho contenteditable (giữ xuống dòng).
  func read() -> String? {
    eval("(()=>{const e=document.getElementById('\(fieldId)');return e.value!==undefined?e.value:e.innerText})()")
  }

  /// Xoá sạch ô và đặt focus vào nó — KHÔNG qua phím, để vkey không thấy gì.
  func clearAndFocus() -> Bool {
    eval("(()=>{const e=document.getElementById('\(fieldId)');if(e.value!==undefined)e.value='';else e.innerHTML='';e.focus();return 'ok'})()") == "ok"
  }
}

/// Chốt an toàn theo PID: trên máy thường có hai Chrome cùng bundle id (hồ sơ thật và
/// hồ sơ tạm của phép đo). Gõ lạc vào hồ sơ thật là gõ chữ vào tab của người dùng.
func assertFrontmostPID(_ pid: pid_t) {
  let f = NSWorkspace.shared.frontmostApplication
  guard f?.processIdentifier == pid else {
    fail("DỪNG: app đang trước là pid \(f?.processIdentifier ?? -1) (\(f?.bundleIdentifier ?? "?")), không phải pid đích \(pid). Không gõ tiếp.")
  }
}

/// Dạng so sánh: NFC + chữ thường (tự viết hoa đầu câu của vkey không tính là lệch).
/// NFC, chữ thường, dấu cách không ngắt (contenteditable của Zalo đổi dấu cách cuối
/// thành U+00A0) về dấu cách, bỏ xuống dòng cuối mà ô soạn tin tự thêm.
func canon(_ s: String) -> String {
  var t = s.precomposedStringWithCanonicalMapping.lowercased().replacingOccurrences(of: "\u{00A0}", with: " ")
  while t.hasSuffix("\n") { t.removeLast() }
  return t
}

/// Xoá phần vừa gõ cho tới khi ô về lại `base`. Đếm Backspace theo grapheme rồi đọc lại:
/// app lưu NFD và xoá theo scalar (Zalo) cần thêm vòng. Không đọc được thì xoá một lần.
func clearBack(to base: String, typed got: String, source: CGEventSource, delayMs: UInt32) {
  backspace(got.count, source: source, delayMs: delayMs)
  for _ in 0..<4 {
    usleep(250_000)
    guard let now = readFocusedValue() else { return }
    let extra = canon(now).count - canon(base).count
    if extra <= 0 { return }
    backspace(extra, source: source, delayMs: delayMs)
  }
}

/// Đo T2: gõ một chuỗi rồi kiểm xem app nhận có ĐÚNG THỨ TỰ không.
/// Đây là ca "push" → "pussh" trong docstring effectiveTypingStrategy.
///
/// Có `--expect`: so với chuỗi mong đợi (NFC, không phân biệt hoa thường) — dùng cho
/// ca tự sửa ở Space và sửa ngược, nơi chữ ra KHÁC chữ gõ. Không có: so với lần đầu.
/// Có `--pid` + `--cdp`: đọc/xoá ô bằng JS trong probe.html, trước mỗi lượt kiểm pid
/// đích còn đang trước, và gõ Return sau mỗi lượt để vkey bỏ ngữ cảnh từ trước
/// (`newWord()`), nên lượt sau không sửa ngược vào chữ của lượt trước.
func cmdOrder(text: String, expect: String?, reps: Int, delayMs: UInt32, wait: Int,
              pid: pid_t?, cdp: CDPField?, guardText: String? = nil) {
  if let pid {
    // `NSRunningApplication.activate()` bị macOS 14+ từ chối khi app gọi không đang
    // trước (kích hoạt hợp tác); System Events thì được.
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    p.arguments = ["-e", "tell application \"System Events\" to set frontmost of (first process whose unix id is \(pid)) to true"]
    try? p.run()
    p.waitUntilExit()
    for _ in 0..<20 where NSWorkspace.shared.frontmostApplication?.processIdentifier != pid {
      usleep(100_000)
    }
    assertFrontmostPID(pid)
    targetPID = pid
  } else {
    assertSafeTarget()
  }
  emptyFieldText = guardText == "@empty" ? nil : guardText
  print("=== ĐO T2: thứ tự phím ===")
  print("app đích  : \(frontmostBundleId() ?? "?")\(pid.map { " (pid \($0))" } ?? "")")
  print("gõ        : \"\(text)\" × \(reps), nhịp \(delayMs)ms/phím")
  if let expect { print("mong đợi  : \"\(expect)\"") }
  countdown(wait)

  let src = makeSource()
  var mismatches = 0
  var samples: [String: Int] = [:]
  var first: String?
  var done = 0
  var stopped: String?
  repLoop: for i in 1...reps {
    if let pid, NSWorkspace.shared.frontmostApplication?.processIdentifier != pid, guardText != nil {
      stopped = "lượt \(i): app khác lên trước"
      break repLoop
    }
    if let pid { assertFrontmostPID(pid) }
    if let guardText {
      // Chat app: chỉ gõ khi ô soạn tin là ô TRỐNG của đúng cuộc chat (Zalo trả chữ gợi
      // ý "… tới My Documents" làm giá trị ô trống). Lệch → dừng, không gõ phím nào.
      // Giữa chừng Zalo có lúc trả "" thay chữ gợi ý cho ô trống: chấp nhận "" chỉ khi phần
      // tử focus vẫn là ô soạn (AXTextArea) và không phải lượt đầu (lượt đầu phải khớp S).
      // S = "@empty": ô trống trả "" (Telegram) — người gọi tự kiểm đúng cuộc chat trước.
      func guardOK(_ raw: String, _ role: String, _ i: Int) -> Bool {
        if guardText == "@empty" { return raw.isEmpty && role == "AXTextArea" }
        return raw == guardText || (i > 1 && raw.isEmpty && role == "AXTextArea")
      }
      var raw = "", role = ""
      for _ in 0..<5 {
        let el = axFocusedElement()
        raw = (el.flatMap { axString($0, kAXValueAttribute as String) } ?? "")
          .trimmingCharacters(in: .whitespacesAndNewlines)
        role = el.flatMap { axString($0, kAXRoleAttribute as String) } ?? ""
        if guardOK(raw, role, i) { break }
        usleep(250_000)
      }
      guard guardOK(raw, role, i) else {
        stopped = "lượt \(i): ô focus [\(role)] là \"\(raw)\", không phải ô trống \"\(guardText)\""
        break repLoop
      }
    }
    let base: String
    if let cdp {
      guard cdp.clearAndFocus() else { fail("CDP: không xoá/focus được ô \(cdp.fieldId).") }
      usleep(150_000)
      base = ""
    } else {
      base = readFocusedValue() ?? ""
    }
    typeString(text, source: src, delayMs: delayMs)
    usleep(400_000)
    let now = (cdp?.read() ?? readFocusedValue()) ?? ""
    let got = now.hasPrefix(base) ? String(now.dropFirst(base.count)) : now
    if first == nil { first = got }
    let bad: Bool
    if let expect {
      bad = canon(got) != canon(expect)
    } else {
      bad = got.unicodeScalars.count != text.unicodeScalars.count || got != first
    }
    if bad {
      mismatches += 1
      samples[got, default: 0] += 1
    }
    if cdp != nil {
      // Return: vkey `newWord()` (bỏ ngữ cảnh), ô <input> không chèn gì.
      if let pid { assertFrontmostPID(pid) }
      tap(kReturn, source: src, delayMs: 50)
    } else {
      if let pid { assertFrontmostPID(pid) }
      clearBack(to: base, typed: got, source: src, delayMs: delayMs)
    }
    usleep(200_000)
    done = i
    if i % 10 == 0 { print("  … \(i)/\(reps), lệch: \(mismatches)") }
  }
  print("")
  print("=== KẾT QUẢ ===")
  if let stopped {
    // Dừng sớm (--guard): in số lượt ĐÃ đo để người gọi cộng dồn rồi chạy tiếp.
    print("--guard dừng ở \(stopped)")
    print("lệch \(mismatches)/\(done) = \(String(format: "%.1f", done > 0 ? Double(mismatches) * 100 / Double(done) : 0))%")
  } else {
    print("lệch \(mismatches)/\(reps) = \(String(format: "%.1f", Double(mismatches) * 100 / Double(reps)))%")
  }
  if let first { print("lượt đầu nhận: \"\(first)\"") }
  for (s, n) in samples.sorted(by: { $0.value > $1.value }).prefix(8) {
    print("  lệch ×\(n): \"\(s)\"")
  }
  print("")
  print("Ngưỡng quyết định: dưới 0,5% thì KHÔNG đáng làm nhánh T2 — ghi số này lại")
  print("rồi bỏ qua, đừng sửa. Trên ngưỡng thì mới tính tới hàng đợi/barrier.")
}

/// App Electron / Chromium (Zalo, Claude, Slack…) chỉ dựng cây AX khi có công nghệ hỗ
/// trợ hỏi tới. Đặt `AXManualAccessibility` (Electron) cho phần tử app thì `AXValue`
/// của ô soạn tin đọc được — `order` không cần `--cdp` nữa. Không đổi gì trong app.
func cmdAXOn(pid: pid_t) {
  let app = AXUIElementCreateApplication(pid)
  AXUIElementSetMessagingTimeout(app, 1.0)
  let r = AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
  print("AXManualAccessibility(pid \(pid)) → \(r == .success ? "đặt được" : "lỗi \(r.rawValue)")")
  usleep(500_000)
}

/// Bấm chuột trái tại (x, y) — toạ độ điểm toàn màn hình, gốc trên-trái. Dùng để chọn
/// cuộc chat "với chính mình" trước khi đo, vì gõ vào chat với người thật sẽ hiện
/// "đang soạn tin" cho họ. Có `--pid`: chỉ bấm khi pid đó đang trước.
func cmdClick(x: Double, y: Double, pid: pid_t?) {
  if let pid { assertFrontmostPID(pid) }
  let src = makeSource()
  let p = CGPoint(x: x, y: y)
  for type in [CGEventType.leftMouseDown, .leftMouseUp] {
    CGEvent(mouseEventSource: src, mouseType: type, mouseCursorPosition: p, mouseButton: .left)?
      .post(tap: .cghidEventTap)
    usleep(60_000)
  }
}

func usage() {
  print("""
    keyprobe — đo tầng gửi phím của vkey (công cụ đo, không phải mã sản phẩm)

    LỆNH
      focus                  In app + AX role + AXValue của ô đang focus (không gõ gì)
      t4    [--delay N] [--wait N]
                             ĐO T4: ô nhập xoá backspace theo scalar hay grapheme
      count [--delay N] [--wait N] [--max N]
                             Đếm số backspace cần để xoá 'ề' (chặt hơn t4 một bậc)
      order --text S [--expect S] [--reps N] [--delay N] [--wait N]
            [--pid P --cdp Tools/probe/cdp.mjs [--field f1]]
                             ĐO T2: gõ S nhiều lần, đếm số lần app nhận sai thứ tự.
                             --expect: chữ phải ra (ca tự sửa ở Space / sửa ngược).
                             --pid + --cdp: Chrome hồ sơ tạm mở probe.html; đọc và xoá ô
                             bằng JS, chỉ gõ khi pid đó đang trước, Return sau mỗi lượt.
                             --guard S: trước mỗi lượt, AXValue của ô phải đúng bằng S
                             (chữ gợi ý của ô trống, vd. "Nhập @, tin nhắn tới My Documents"),
                             không thì dừng. Dùng cho app chat: chỉ gõ vào chat với chính mình.
      type  --text S [--delay N] [--wait N]
                             Chỉ gõ, không đo (để thử tay)
      axon  --pid P          Bật cây AX của app Electron (AXManualAccessibility) để
                             `focus` / `order` đọc được ô soạn tin
      click --x X --y Y [--pid P]
                             Bấm chuột trái tại điểm (x, y); có --pid thì chỉ bấm khi
                             app đó đang trước

    THAM SỐ
      --delay N   ms giữa hai phím (mặc định 50; 30 = gõ nhanh, 80 = thong thả)
      --wait N    giây đếm ngược trước khi bắt đầu (mặc định 5)
      --reps N    số lần lặp cho `order` (mặc định 50)
      --max N     trần backspace cho `count` (mặc định 6)
      --keep-stats  không tắt thống kê gõ của vkey trong lúc đo (mặc định: tắt
                  `statistics-enabled` ở dev.longht.vkey và .dev, trả lại khi thoát)

    ĐIỀU KIỆN
      - Cần quyền Accessibility cho terminal đang chạy công cụ này.
      - vkey phải ĐANG BẬT, chế độ tiếng Việt, kiểu Telex (cho t4/count).
      - Từ chối chạy khi app đang focus là terminal — gõ nhầm vào vim là mất dữ liệu.

    VÌ SAO NÓ CHẠY ĐƯỢC
      Chỉ `CGEventSource(stateID: .hidSystemState)` cho eventSourceStateID == 1,
      tức đi qua được bộ lọc self-event của vkey. vkey xử lý phím từ đây y hệt
      phím người gõ. `.privateState` và `.combinedSessionState` đều bị bỏ qua.
    """)
}

// MARK: - Không làm bẩn thống kê gõ

/// Phím robot đi qua vkey như phím người gõ, nên vkey ghi chúng vào thống kê
/// (`~/Library/Application Support/vkey/stats`, chung cho bản cài và bản dev) và vào mô hình
/// thói quen dùng để xếp hạng tự sửa. Đợt đo tháng 12/2026 đã bơm hàng nghìn lần
/// "làm việc đi", "máy bay xa"… vào thói quen thật. Lệnh có gõ phím tắt `statistics-enabled`
/// ở cả hai miền trong lúc chạy rồi trả lại giá trị cũ khi thoát (kể cả Ctrl-C).
/// `--keep-stats` để giữ nguyên.
enum StatsPause {
  static let domains = ["dev.longht.vkey", "dev.longht.vkey.dev"]
  static let key = "statistics-enabled" as CFString
  /// Giá trị cũ của từng miền; `nil` = chưa đặt (mặc định bật).
  nonisolated(unsafe) static var saved: [String: CFPropertyList?] = [:]

  static func begin() {
    for d in domains {
      saved[d] = CFPreferencesCopyAppValue(key, d as CFString)
      CFPreferencesSetAppValue(key, kCFBooleanFalse, d as CFString)
      CFPreferencesAppSynchronize(d as CFString)
    }
    atexit { StatsPause.restore() }
    for sig in [SIGINT, SIGTERM, SIGHUP] {
      signal(sig) { s in
        StatsPause.restore()
        signal(s, SIG_DFL)
        raise(s)
      }
    }
    print("Thống kê gõ của vkey tạm tắt trong lúc đo (trả lại khi thoát).")
    // `kill -9` không chạy được atexit / bộ xử lý tín hiệu: in sẵn lệnh trả lại bằng tay.
    let undo = domains.map { d in
      if let v = saved[d] ?? nil, CFGetTypeID(v) == CFBooleanGetTypeID() {
        return "defaults write \(d) statistics-enabled -bool \(CFBooleanGetValue((v as! CFBoolean)) ? "true" : "false")"
      }
      return "defaults delete \(d) statistics-enabled"
    }.joined(separator: "; ")
    print("Nếu keyprobe bị giết cứng (kill -9), trả lại bằng: \(undo)")
  }

  static func restore() {
    guard !saved.isEmpty else { return }
    for (d, v) in saved {
      CFPreferencesSetAppValue(key, v ?? nil, d as CFString)
      CFPreferencesAppSynchronize(d as CFString)
    }
    saved.removeAll()
  }
}

// MARK: - Vào lệnh

var args = Array(CommandLine.arguments.dropFirst())
guard let cmd = args.first else {
  usage()
  exit(1)
}
args = Array(args.dropFirst())

func intArg(_ name: String, _ def: Int) -> Int {
  guard let i = args.firstIndex(of: name), i + 1 < args.count, let v = Int(args[i + 1]) else { return def }
  return v
}
func strArg(_ name: String, _ def: String) -> String {
  guard let i = args.firstIndex(of: name), i + 1 < args.count else { return def }
  return args[i + 1]
}

if !AXIsProcessTrusted() {
  fail("""
    Chưa có quyền Accessibility cho tiến trình đang chạy công cụ này.
    Cấp trong System Settings → Privacy & Security → Accessibility cho terminal của bạn,
    rồi chạy lại. (Không có quyền thì đọc ngược AXValue luôn trả nil.)
    """)
}

if ["t4", "count", "order", "type"].contains(cmd), !args.contains("--keep-stats") {
  StatsPause.begin()
}

let delay = UInt32(intArg("--delay", 50))
let wait = intArg("--wait", 5)

switch cmd {
case "focus": cmdFocus()
case "axon": cmdAXOn(pid: pid_t(intArg("--pid", 0)))
case "click":
  let pidArg = intArg("--pid", 0)
  cmdClick(
    x: Double(strArg("--x", "")) ?? -1, y: Double(strArg("--y", "")) ?? -1,
    pid: pidArg > 0 ? pid_t(pidArg) : nil)
case "t4": cmdMeasureT4(delayMs: delay, wait: wait)
case "count": cmdCountBackspaces(delayMs: delay, wait: wait, maxBS: intArg("--max", 6))
case "order":
  let pidArg = intArg("--pid", 0)
  let cdpScript = strArg("--cdp", "")
  let cdp = cdpScript.isEmpty ? nil : CDPField(script: cdpScript, fieldId: strArg("--field", "f1"))
  let expectArg = strArg("--expect", "")
  cmdOrder(
    text: strArg("--text", "push"), expect: expectArg.isEmpty ? nil : expectArg,
    reps: intArg("--reps", 50), delayMs: delay, wait: wait,
    pid: pidArg > 0 ? pid_t(pidArg) : nil, cdp: cdp,
    guardText: strArg("--guard", "").isEmpty ? nil : strArg("--guard", ""))
case "type":
  // `--bs N` gửi N phím Backspace SAU phần text. Phải nằm trong CÙNG một binary
  // với phần gõ: macOS cấp quyền Accessibility theo từng executable, nên một
  // binary phụ vừa biên dịch sẽ post event vào hư không mà không báo lỗi gì.
  assertSafeTarget()
  countdown(wait)
  let src = makeSource()
  let text = strArg("--text", "")
  if !text.isEmpty { typeString(text, source: src, delayMs: delay) }
  let nbs = intArg("--bs", 0)
  if nbs > 0 {
    usleep(300_000)
    backspace(nbs, source: src, delayMs: delay)
  }
case "help", "-h", "--help": usage()
default:
  usage()
  exit(1)
}
