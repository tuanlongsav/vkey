// bscoalesce — công cụ ĐO: một chuỗi Backspace tổng hợp có tới ĐỦ ô nhập không, khi
// (a) TÁI DÙNG một cặp CGEvent cho mọi phím (cách `EventSimulator.sendBackspace` tới
// 6.5) so với (b) tạo cặp MỚI cho từng phím (OpenKey PR #333: event tái dùng mang cùng
// timestamp, app có thể gộp hai phím thành một). KHÔNG phải mã sản phẩm.
//
// Event đi `.privateState` + `.cgSessionEventTap` y như vkey tự phát, nên vkey bỏ qua
// chúng (bộ lọc self-event): phép đo chỉ đo app đích.
//
// Nhắm theo PID và TỪ CHỐI gửi nếu pid đó không đang trước (hai Chrome cùng bundle id).
// Đọc/ghi ô bằng JS qua `cdp.mjs` (shell không đọc được AX — README, cạm bẫy 1).
//
// Chạy (Chrome hồ sơ tạm mở Tools/probe/probe.html, cổng 9222):
//   swiftc -O Tools/probe/bscoalesce.swift -o /tmp/bscoalesce
//   /tmp/bscoalesce <pid> Tools/probe/cdp.mjs [reps=20] [field=f1]
// In bảng: số Backspace gửi · nhịp nghỉ µs · kiểu event → số phím bị mất / tổng.

import AppKit
import Foundation

let a = CommandLine.arguments
guard a.count >= 3, let pid = Int32(a[1]) else {
  print("usage: bscoalesce <pid> <cdp.mjs> [reps] [field]"); exit(2)
}
let cdpScript = a[2]
let reps = a.count > 3 ? Int(a[3]) ?? 20 : 20
let field = a.count > 4 ? a[4] : "f1"

func js(_ expr: String) -> String? {
  let p = Process()
  p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
  p.arguments = ["node", cdpScript, expr]
  let out = Pipe()
  p.standardOutput = out
  p.standardError = FileHandle.nullDevice
  do { try p.run() } catch { return nil }
  p.waitUntilExit()
  guard p.terminationStatus == 0 else { return nil }
  var s = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
  if s.hasSuffix("\n") { s.removeLast() }
  return s
}

func guardFront() {
  let f = NSWorkspace.shared.frontmostApplication
  guard f?.processIdentifier == pid else {
    print("DỪNG: app đang trước là pid \(f?.processIdentifier ?? -1) (\(f?.bundleIdentifier ?? "?")), không phải \(pid).")
    exit(1)
  }
}

let filler = String(repeating: "x", count: 40)
// <input>/<textarea> dùng `value`; contenteditable (Messenger, Slack…) dùng text + Range.
func fill() -> Bool {
  js("""
    (()=>{const e=document.getElementById('\(field)');e.focus();
    if(e.value!==undefined){e.value='\(filler)';e.setSelectionRange(40,40);return 'ok'}
    e.textContent='\(filler)';const r=document.createRange();r.selectNodeContents(e);r.collapse(false);
    const s=getSelection();s.removeAllRanges();s.addRange(r);return 'ok'})()
    """) == "ok"
}
func length() -> Int? {
  js("(()=>{const e=document.getElementById('\(field)');return (e.value!==undefined?e.value:e.textContent).length})()")
    .flatMap { Int($0) }
}

guard let src = CGEventSource(stateID: .privateState) else { print("không tạo được source"); exit(1) }
let kDelete: CGKeyCode = 0x33

func post(count: Int, delayUs: UInt32, fresh: Bool) {
  var reused: (CGEvent, CGEvent)?
  if !fresh,
     let d = CGEvent(keyboardEventSource: src, virtualKey: kDelete, keyDown: true),
     let u = CGEvent(keyboardEventSource: src, virtualKey: kDelete, keyDown: false)
  {
    d.flags = .maskNonCoalesced
    u.flags = .maskNonCoalesced
    reused = (d, u)
  }
  for i in 0..<count {
    let pair: (CGEvent, CGEvent)
    if let reused {
      pair = reused
    } else {
      guard let d = CGEvent(keyboardEventSource: src, virtualKey: kDelete, keyDown: true),
            let u = CGEvent(keyboardEventSource: src, virtualKey: kDelete, keyDown: false)
      else { return }
      d.flags = .maskNonCoalesced
      u.flags = .maskNonCoalesced
      pair = (d, u)
    }
    pair.0.post(tap: .cgSessionEventTap)
    pair.1.post(tap: .cgSessionEventTap)
    if delayUs > 0 && i < count - 1 { usleep(delayUs) }
  }
}

if let app = NSRunningApplication(processIdentifier: pid) { app.activate(); usleep(500_000) }
guardFront()
print("đích pid \(pid), ô \(field), \(reps) lượt mỗi ô")
print("bs  nghỉµs  kiểu     mất/tổng")
for count in [2, 3, 5, 8] {
  for delay: UInt32 in [0, 800, 2000] {
    for fresh in [false, true] {
      var lost = 0
      for _ in 0..<reps {
        guardFront()
        guard fill() else { print("CDP: không đặt được ô"); exit(1) }
        usleep(100_000)
        post(count: count, delayUs: delay, fresh: fresh)
        usleep(250_000)
        guard let len = length() else { print("CDP: không đọc được ô"); exit(1) }
        lost += count - (filler.count - len)
      }
      let kind = fresh ? "mới    " : "tái dùng"
      print(String(format: "%2d  %6d  %@  %d/%d", count, delay, kind, lost, count * reps))
    }
  }
}
_ = js("(()=>{const e=document.getElementById('\(field)');if(e.value!==undefined)e.value='';else e.textContent='';return 'ok'})()")
