# Tools/probe — bộ đo tầng gửi phím

Công cụ **ĐO**, không phải mã sản phẩm. Không có gì ở đây được biên dịch vào app.

Lý do tồn tại: ba lỗi tầng transport (T1 đổi app giữa từ, T2 thứ tự phím,
T3 trục NFC/NFD lật giữa từ) đã bị vá hỏng hai lần liên tiếp, và cả hai lần đều
vì **sửa trước khi đo**. Thư mục này làm phép đo rẻ đi tới mức không còn cớ bỏ qua.

---

## Kết quả đã đo — T4: đơn vị xoá của ô nhập

**Câu hỏi treo từ v4.14:** một phím Backspace ăn *một scalar* hay *trọn một cụm
chữ có dấu*? Trục NFC/NFD cho Zalo/Messenger/Chrome web content phụ thuộc câu
trả lời này, và trước đợt đo nó chỉ là **giả định**.

Đo ngày 2026-08-23, macOS 26 (Tahoe), Apple Silicon. Đặt sẵn `x` + `ề` vào ô ở
hai dạng chuẩn hoá, gửi **đúng một** Backspace, đọc lại. **vkey không tham gia
phép đo** — đo chính bản thân ô nhập.

| Engine | Ô | Lưu NFC (`x` `U+1EC1`) | Lưu NFD (`x` `e U+0302 U+0300`) | Kết luận |
|---|---|---|---|---|
| **AppKit** (TextEdit) | NSTextView | → `x` (bớt 1 scalar) | → `x` (**bớt 3 scalar**) | **xoá theo GRAPHEME** |
| **Blink** (Chrome 2026) | `<input type=text>` | → `x` (bớt 1 scalar) | → `x` `e U+0302` (**bớt 1 scalar**) | **xoá theo SCALAR** |
| **Blink** | `contenteditable` | → `x` (bớt 1 scalar) | → `x` `e U+0302` (**bớt 1 scalar**) | **xoá theo SCALAR** |

`contenteditable` là loại ô Zalo / Messenger / Slack / Discord dùng để soạn tin.

### Nghĩa là gì với vkey

**Hai engine xoá theo hai đơn vị khác nhau.** AppKit ăn trọn cụm 3 scalar; Blink
bóc từng scalar một.

Nhưng điều đó **không** biến nhánh nào hiện tại thành sai, vì bất biến v4.15
(*dạng phát ra == dạng dùng để đếm*) làm cả hai nhánh tự nhất quán:

- **Nhánh NFD** (Zalo, Messenger, Slack, Discord — Electron ngoài whitelist):
  vkey phát NFD nên ô giữ NFD; vkey đếm scalar; Blink xoá scalar. **Khớp.**
- **Nhánh NFC** (Chrome web content từ v4.21): vkey phát NFC nên ô giữ NFC; ở
  dạng NFC thì 1 grapheme == 1 scalar, nên đếm grapheme cũng ra đúng số. **Khớp.**

⇒ **Trục hiện tại của Zalo/Messenger là ĐÚNG.** Câu hỏi treo đã đóng, và lỗi
"mất chữ" ở các app đó **không phải** lỗi trục chuẩn hoá. Nên tìm ở T1 (đổi app
giữa từ) và T2 (thứ tự phím) thay vì tiếp tục nghi ngờ NFC/NFD.

⚠️ **Rủi ro còn lại, chưa đo:** cả hai nhánh chỉ đúng khi ô chứa chữ **do chính
vkey phát ra**. Nếu ô đang chứa chữ đến từ nguồn khác ở dạng khác — dán vào, app
tự điền, hoặc chữ gõ trước khi đổi app — thì số đếm lệch. Đây là ca đáng đo tiếp.

---

## Kết quả đã đo — bộ nhớ phình khi dựng lại HUD (v4.28 → v4.29)

**Trên máy thật** — v4.28 chạy liên tục 9 ngày, footprint 551 MB. Đo bằng
`vmmap --summary` + `heap` trên tiến trình đang chạy:

| Loại | Số lượng | Chia cho số vùng 16 KB |
|---|---|---|
| Vùng `shared memory` 16 KB | 27.808 (435 MB, 92% đã bị nén/swap) | 1 |
| `NSKeyValueDependencyContext` (AppKit) | 56.065 | 2,02 |
| `NSKeyValueDependency` (AppKit) | 112.290 | 4,04 |

Heap chỉ còn 2–3 view HUD đang sống, tức view cũ **được** giải phóng; thứ còn
lại là dữ liệu nội bộ của AppKit kèm trang shared memory. Tỉ lệ cố định cho thấy
cả ba sinh ra từ cùng một sự kiện, khoảng 28.000 lần ≈ 3.100 lần/ngày — đúng cỡ
số lần HUD đoán từ hiện (v4.28 dựng `NSHostingController` mới mỗi lần hiện).

> ⚠️ **Đính chính (26/09/2026, đo trên v4.29):** kết luận "cả ba cùng một sự
> kiện" **sai cho cột shared memory**. ctx/dep đúng là của HUD; còn 27.808 vùng
> 16 KB là của **event source** — xem mục kế tiếp. Tỉ lệ 1 : 2 : 4 trùng hợp vì
> cả số lần hiện HUD lẫn số lần thay chữ đều tỉ lệ với số từ đã gõ.

**`hudleak` trên GitHub Actions** (macOS 15.7, Xcode 16.4, máy ảo), 300 lần mỗi kiểu:

| Kiểu | shared memory | `…Context` | `NSKeyValueDependency` |
|---|---|---|---|
| `rebuild` (cách v4.28) | +2 | +600 | +6.000 |
| `hosting` (dựng lại, view không blur) | +2 | +600 | +5.400 |
| `blur` (chỉ gắn/gỡ NSVisualEffectView) | 0 | 0 | +300 |
| `reuse` (cách v4.29) | 0 | 0 | 0 |
| `reuse-hide` (v4.29 + ẩn/hiện mỗi lần) | 0 | 0 | 0 |

⇒ **Thủ phạm là tạo NSHostingController/NSHostingView mới** trong panel sống
lâu: +2 context mỗi lần, đúng tỉ lệ trên máy thật, kể cả khi view không có lớp
blur. Dùng lại khung thì không tăng, kể cả khi ẩn/hiện. Rò nằm trong framework
nên chỉ tránh được bằng cách **không dựng lại** — xem comment ở
`PredictionHUDWindow.show`.

⚠️ Trên máy ảo macOS 15.7, vùng shared memory **không** tăng theo — vì nó vốn
không đến từ HUD (xem mục kế tiếp). Thước đo rò HUD là ctx/dep, không phải shm.

```bash
swiftc -parse-as-library -O Tools/probe/hudleak.swift -o /tmp/hudleak
/tmp/hudleak rebuild 300     # rebuild | reuse | reuse-hide | hosting | blur
```

---

## Kết quả đã đo — shared memory 16 KB là event source, không phải HUD (v4.29)

**Triệu chứng** — cài 4.29 (HUD đã dùng lại khung), đo 22 phút gõ trên máy thật:
ctx/dep đứng yên (47/242), nhưng `shared memory` tăng 17 → 110.

**Ai giữ vùng đó** — `leaks <pid> --outputGraph=x.memgraph` rồi
`leaks --trace=<địa chỉ vùng> x.memgraph`: mọi vùng tăng thêm chỉ có một root,
`SkyLight get_cache()::cache` → khối 768 B → nút 16 B → vùng 16 KB `r--/r--`.
`get_cache()` nằm cạnh `server_create_event_source_state`,
`CGSEventSourceShmemCreateFromMemoryEntry`,
`CGSEventSourceCache::server_get_event_source_state_for_id` trong bảng symbol
của SkyLight (tra bằng `lldb` → `image dump symtab SkyLight` trên một tiến trình
AppKit bất kỳ) — tức là **cache trạng thái `CGEventSource`**.

**Cơ chế** (tái hiện ngoài vkey, chỉ tạo rồi huỷ source, không post phím nào):

| Tạo 50 lần | shm trước → sau | stateID khác nhau |
|---|---|---|
| `CGEventSource(stateID: .combinedSessionState)` | 1 → 1 | 1 |
| `CGEventSource(stateID: .privateState)` | 1 → **52** | 50 |

Mỗi source private có một state riêng kèm một trang 16 KB; SkyLight giữ trang
đó tới khi tiến trình thoát, **kể cả khi source đã được giải phóng**.

**Trong vkey** — mỗi lần thay chữ (batch / stepByStep / hybrid / fallback
axDirect / Option+Backspace) tạo một `.privateState` mới. `keyprobe type` 20 lần
`cas ` vào TextEdit: 4.29 → **+20** vùng; bản dùng chung một source
(`EventSimulator.privateEventSource()`) → +2 (lần tạo source đầu tiên), rồi thêm
5×`text ` (đường Option+Backspace) + `tieengs vieetj abc` → **+0**, chữ ra đúng,
Option không kẹt.

Khoá bằng ba test `PrivateEventSourceTests`: source phải là một object dùng lại
và vẫn private (stateID ≠ 1); 40 lần lấy source không được thêm quá 4 vùng shm
(đếm bằng `vmmap` trên chính tiến trình test); và cả cây `vkey/` chỉ có một chỗ
viết `CGEventSource(stateID: .privateState)`.

---

## keyprobe — robot gõ

```bash
swiftc -O Tools/probe/keyprobe.swift -o /tmp/keyprobe
/tmp/keyprobe help
```

**Vì sao nó lái được vkey.** Chỉ `CGEventSource(stateID: .hidSystemState)` sinh
ra event mang `eventSourceStateID == 1`, tức **đi qua được** bộ lọc self-event của
vkey (`EventHook.swift` bỏ qua mọi event có stateID != 1). Đo tại chỗ:

```
hidSystemState         eventSourceStateID = 1           → vkey XỬ LÝ
combinedSessionState   eventSourceStateID = 0           → vkey BỎ QUA
privateState           eventSourceStateID = 371959864   → vkey BỎ QUA
```

Đã xác nhận end-to-end: `/tmp/keyprobe type --text "eef"` vào TextEdit cho ra
`ề` — vkey xử lý phím robot **y hệt** phím người gõ. Nghĩa là **gõ thử tự động
hoá được ngay hôm nay**, không cần thêm cửa debug nào vào app.

(Cũng xác nhận bộ lọc self-event đang đúng: vkey phát bằng `.privateState` /
`.combinedSessionState`, cả hai đều không quay lại engine. **Đừng "sửa" nó.**)

### Hai cạm bẫy đã đâm phải, ghi lại để khỏi mất thời gian lần sau

1. **Tiến trình shell KHÔNG đọc được Accessibility.** `AXIsProcessTrusted()` trả
   `true` nhưng mọi `AXUIElementCopyAttributeValue` đều thất bại (-25204). Nên
   `keyprobe focus` / `t4` / `count` — vốn đọc ngược bằng AX — **không dùng được
   từ terminal**. Đọc ngược phải đi đường khác: AppleScript (app scriptable) hoặc
   CDP (trang web). Đây đúng là lý do trước đây phải làm file-diag *bên trong* vkey.
2. **macOS cấp quyền Accessibility theo từng executable.** Một binary phụ vừa
   biên dịch sẽ `post()` event vào hư không, **không báo lỗi gì cả**. Bắn phím và
   bắn backspace phải nằm trong **cùng một** binary — đó là lý do `--bs N` là cờ
   của `type` chứ không phải công cụ riêng.

### Đo trên app chat thật (GĐ5)

```bash
/tmp/keyprobe axon --pid <pid Zalo>          # bật cây AX của Electron (AXManualAccessibility)
/tmp/keyprobe click --x X --y Y --pid <pid>  # chọn cuộc chat với chính mình
/tmp/keyprobe order --text 'lmaf vieecj ddi' --expect 'làm việc đi' --reps 100 --delay 30 \
  --wait 0 --pid <pid> --guard 'Nhập @, tin nhắn tới My Documents'   # Telegram: --guard @empty
```

`--guard` kiểm trước MỖI lượt rằng ô đang focus là ô soạn trống (Zalo trả chữ gợi ý của ô
trống làm `AXValue`, nên chữ gợi ý ấy định danh luôn cuộc chat). Lệch thì dừng, in số lượt
đã đo, không gõ phím nào nữa. Đọc lại khi không có `--cdp` thử tới ~1 s, đi qua phần tử app
khi system-wide không trả phần tử focus (Zalo), so sau khi đổi U+00A0 về dấu cách và bỏ
xuống dòng cuối, và xoá phần vừa gõ cho tới khi ô về lại như cũ (Zalo xoá theo scalar).
Không bao giờ gửi Return khi không có `--cdp`: gõ vào chat thật không gửi tin nào.

### An toàn

`keyprobe` **từ chối chạy** khi app đang focus là terminal (Terminal, iTerm2,
Ghostty, Warp, Alacritty, WezTerm, kitty, Termius, Console…). Gõ nhầm vào `vim`
ở normal mode là mất dữ liệu. Không có cờ để bỏ qua chốt này.

### Không làm bẩn thống kê gõ (từ 2026-12-12)

vkey ghi phím robot vào thống kê y như phím người gõ, mà thống kê nằm chung một chỗ cho bản
cài và bản dev (`~/Library/Application Support/vkey/stats`) và nuôi mô hình thói quen dùng để
xếp hạng tự sửa. Các đợt đo GĐ3–GĐ5 đã ghi hàng nghìn lần "làm việc đi", "máy bay xa người
việt nam", `lmaf → làm` vào thói quen thật của máy chính (đã gỡ tay ngày 2026-12-12, bản sao
lưu trước khi gỡ ở `~/Library/Application Support/vkey/stats-truoc-go-robot-20261212/`).

Nay các lệnh có gõ phím (`t4`, `count`, `order`, `type`) tắt `statistics-enabled` ở cả
`dev.longht.vkey` lẫn `dev.longht.vkey.dev` trong lúc chạy và trả lại giá trị cũ khi thoát,
kể cả khi Ctrl-C hay `fail()`. `--keep-stats` để giữ nguyên. Đã thử việc tắt/trả lại trên một
miền thử; chưa đo lại bằng app đang chạy rằng vkey ngừng ghi ngay khi cờ đổi từ tiến trình
khác — lần đo robot tới, xem `stats/current.json` không đổi `wordsTotal` sau lượt đo.

---

## probe.html + cdp.mjs — đo phía Blink

```bash
# Chrome RIÊNG, hồ sơ tách rời — không đụng hồ sơ hay thiết lập của bạn
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
  --remote-debugging-port=9222 --user-data-dir=/tmp/vkey-probe-profile \
  --no-first-run --new-window "file://$PWD/Tools/probe/probe.html" &

node Tools/probe/cdp.mjs '(() => document.title)()'
```

**Vì sao đọc bằng JS chứ không bằng AX:** Chrome không phơi web content ra AX
theo cách vkey đọc được, và ngay cả khi đọc được thì AX có thể chuẩn hoá chuỗi
trên đường ra — phép đo "đọc lại rồi so" sẽ **nói dối** về dạng lưu thật.

**Vì sao dùng CDP chứ không dùng AppleScript:** Chrome mặc định tắt "Allow
JavaScript from Apple Events". Đó là thiết lập của người dùng; bật nó là việc
của họ, không phải của công cụ. Chrome riêng + CDP không đụng gì tới hồ sơ thật.

⚠️ **Dựng chuỗi NFC/NFD THẲNG TRONG JS** (`'ề'`), đừng truyền chuỗi
Unicode qua shell — lần đo đầu chuỗi NFD bị chuẩn hoá trên đường đi và cho ra số
liệu mâu thuẫn (cột "trước" giống nhau nhưng cột "sau" khác nhau). Dấu hiệu nhận
biết: hai dạng chuẩn hoá lại hiện cùng một dãy code point.

---

## Kết quả đã đo — mã phím của event chỉ mang Unicode (v4.32 → v4.33)

**Lỗi:** v4.32 "không gõ được tiếng Việt": dấu không ra, mất chữ giữa/cuối, mất
cả cụm — ở **mọi** app (native, Electron, terminal). 441/441 test vẫn pass, vì
test không chạm tầng gửi event thật.

**Nguyên nhân:** v4.32 đổi `EventSimulator.KeyCode.unicodeOnly` từ `0` sang
`0xFF` theo suy diễn "mã này không sinh ký tự". `0xFF` không phải mã phím ảo hợp
lệ (virtual keycode chỉ 7 bit) → app bỏ im lặng **cả event**, nên chuỗi Unicode
đi kèm không bao giờ tới. Backspace (`0x33`) vẫn hợp lệ nên vẫn xoá chữ cũ: vkey
xoá rồi không chèn lại được gì.

**Phép đo** (`kcsweep.swift` cho TextEdit/AppKit, `kcpost.swift` + `cdp.mjs` cho
ô `<input>` trong Chrome; event `.privateState` — đúng loại vkey tự phát):

| virtualKey | TextEdit (AppKit) | Chrome (Blink) | ghi chú |
|---|---|---|---|
| **0** (phím A) | chữ tới đúng | chữ tới đúng | mã dùng tới v4.31, đã trả lại ở v4.33 |
| 10 (ISO §) | chữ tới đúng | chữ tới đúng | sinh "§" trên bàn phím ISO nếu app chèn ký tự của mã phím |
| 90 (F20) | chữ tới đúng | chữ tới đúng | chưa đo rủi ro app bind F20 |
| 110 (Menu) | chữ tới đúng | chữ tới đúng | chưa đo rủi ro app mở context menu |
| 64, 79, 80, 106 (F17–F19, F16) | **mất trắng** | — | AppKit gắn cờ `.function`, `NSEvent.characters` rỗng |
| 126 (Up) | **mất trắng** | — | cùng lý do |
| **255 (0xFF)** | **mất trắng** | **mất trắng** | ngoài dải 7 bit |

**Giả thuyết của v4.32 KHÔNG tái hiện được.** v4.32 ghi "Chromium, Electron và
Claude Desktop chèn cả ký tự của mã phím lẫn chuỗi Unicode (`google` →
`gooogle`)". Đo lại với mã `0` vào ô `<input>` Chrome: gửi `google` nhận đúng
`google`, gửi `Việt` nhận đúng `Việt`, gửi `ề` nhận đúng `ề` — không ký tự ký
sinh nào. Chú ý chính triệu chứng đã tự tố: `gooogle` thừa chữ **o**, không phải
chữ **a** — mã phím A không giải thích được nó. Nếu lỗi thừa chữ còn gặp thì đo
lại bằng hai probe trên, **đừng đổi hằng số theo suy diễn**.

**Chốt lại:** hằng số đó là điểm thắt cổ chai của cả 5 đường gửi chữ. Trước khi
đổi nó, chạy `kcsweep` trên app native **và** `kcpost` + `cdp.mjs` trên Blink.
Hai test `UnicodeOnlyKeyCodeTests` chặn sẵn hai nhóm mã xấu đã biết (ngoài 7 bit,
và phím chức năng), nhưng test không thay được phép đo trên app thật.

---

## Kết quả đã đo — cờ "Shift thật" và phạm vi gỡ cờ Shift (v4.32 → v4.33)

**Cơ chế:** `InputProcessor.hardwareShiftDown` phân biệt Shift THẬT với "Shift
chỉ dính trên event" bằng cách nghe `flagsChanged`; khi cờ là `false`,
`passThrough` gỡ `.maskShift` khỏi event trả về app.

**Phép đo** (`shifttest.swift` dựng hai ca, `evlog.swift` đọc chuỗi event,
`arrowtest.swift` đo thiệt hại; tất cả post vào `.cghidEventTap`):

| ca | chuỗi event vkey nhận | kết quả |
|---|---|---|
| Shift thật | `flagsChg kc=56 SHIFT` → `keyDown SHIFT` | `xin Chao` |
| Shift kẹt | chỉ `keyDown SHIFT` | `xin chao` |

Cơ chế chạy đúng như thiết kế. Nhưng hai ca này là **cùng một thứ** dưới mắt
vkey khi `flagsChanged` bị mất — dòng cập nhật cờ nằm sau hai early-return của
`handleTapEvent`, nên Shift nhấn/thả trong lúc hệ thống vô hiệu tap, lúc tap
gắn lại, hoặc lúc quyền Trợ năng mất rồi được cấp lại, đều không tới.

**Thiệt hại khi cờ mắc sai** — v4.32 gỡ cờ Shift trên MỌI phím:

| phép đo | v4.32 | sau khi thu phạm vi |
|---|---|---|
| `"abc"` + Shift+Left + `"x"` | **`abxc`** (chỉ dời con trỏ) | `abx` (chọn rồi ghi đè) |
| Shift+Enter trong app chat | mất Shift → **gửi tin dở** | giữ Shift → xuống dòng |
| Shift kẹt trên phím chữ | `chao` | `chao` (không đổi) |
| Shift thật trên phím chữ | `Chao` | `Chao` (không đổi) |

**Hai nguồn sự thật đã thử và loại:**

- `CGEventSource.flagsState(.hidSystemState)` báo `true` ở **cả hai** ca (event
  đi qua HID tap cũng cập nhật trạng thái modifier của WindowServer), nên KHÔNG
  phân biệt được Shift kẹt. Chỉ dùng được để **đồng bộ lại** cờ sau khi tap
  gián đoạn — đó là cách đang dùng.
- `NSEvent.modifierFlags` trễ một event: ở `flagsChanged` Shift-down nó còn báo
  `false`, ở Shift-up nó còn báo `true`. Đừng dùng cho quyết định theo từng phím.

**Còn treo — lỗi GỐC chưa tái hiện được.** v4.32 vá "chữ cái thứ hai đầu câu bị
viết hoa" (`Việt` → `VIệt`). Với event tổng hợp thì không dựng lại được: `evlog`
cho thấy event HID ngay sau chữ hoa tổng hợp **không** mang Shift, và gõ
`ok. vieetj` ra đúng `ok. Việt`. Nghĩa là chẩn đoán "macOS giữ Shift trên phím
kế tiếp" chưa được kiểm trên **bàn phím thật**. Ai muốn gỡ `hardwareShiftDown`:
chạy `evlog` rồi gõ tay một câu bắt đầu bằng chữ thường sau dấu `.`, xem event
thật có `SHIFT` hay không. Đừng gỡ theo suy diễn, và cũng đừng mở rộng phạm vi
gỡ cờ theo suy diễn.

---

## Kết quả đã đo — ai đang giữ secure input (2026-11-10)

**Câu hỏi:** khi cờ `CGSIsSecureEventInputSet()` bật, đọc ở đâu ra tiến trình
đang giữ? Có hai nơi mang cùng khoá `kCGSSessionSecureInputPID`.

Đo trên MacBook, macOS 27 (Darwin 27.2), bằng một CLI chỉ đọc (không cần quyền
Trợ năng), lúc Chrome bỏ quên một ô mật khẩu ở nền:

| Thời điểm | App đang trước | Cờ | IORegistry `IOConsoleUsers` | `CGSessionCopyCurrentDictionary()` |
|---|---|---|---|---|
| Chrome nền giữ | Claude | bật | **3788 = Chrome** | 34995 = Claude |
| vài giây sau | Zalo | bật | **3788 = Chrome** | 75132 = Zalo |
| sau khi Chrome được đưa lên trước | Chrome → Claude | tắt | rỗng | `nil` |

⇒ **IORegistry cho biết đúng ai giữ** và về rỗng ngay khi tiến trình đó nhả.
Dictionary của session thì chạy theo app ĐANG TRƯỚC — không dùng để tìm thủ
phạm được. `EventHook.systemSecureInputOwnerPID()` đọc IORegistry vì thế.

Một process khác gọi `EnableSecureEventInput()` trong lúc Chrome đang giữ không
làm đổi giá trị nào trong hai nơi trên.

---

## Kết quả đã đo — T2: phím đi thẳng vượt lệnh thay chữ còn dở (2026-12-10/11)

**Câu hỏi:** vkey phát lệnh thay chữ bất đồng bộ trên `simulationQueue`, còn phím nó
cho đi thẳng (`passThrough`) thì tới app ngay. Ở app `.stepByStep`, một lần sửa ngược
(xoá ~8 ký tự, gõ lại ~9 ký tự, 2 ms mỗi phím) kéo dài ~40–60 ms. Phím người dùng gõ
trong khoảng đó có rơi vào giữa chữ đang gõ lại không?

**Cách đo:** `keyprobe order --expect … --pid <Chrome đo> --cdp Tools/probe/cdp.mjs`
vào ô `<input>` của `probe.html` trong Chrome hồ sơ tạm, đặt Chrome = "Từng phím" trong
Cài đặt vkey (khoá `app-sending-modes`, giá trị `"\"stepByStep\""`), tắt Thống kê.
Đọc và xoá ô bằng JS, Return sau mỗi lượt để vkey bỏ ngữ cảnh. Mỗi ô 30 lượt, macOS 27,
MacBook. Bốn ca: sửa ngược `lmaf vieecj ddi` → "làm việc đi"; tự sửa ở Space + sửa ngược
`mayy bay xa` → "máy bay xa"; thay chữ trong từ `tieengs vieetj nam`; đối chứng `push`.

| Nhịp (ms/phím) | `lmaf vieecj ddi` | `mayy bay xa` | `tieengs vieetj nam` | `push` |
|---|---|---|---|---|
| **6.5**, 80 | 0/30 | 0/30 | 1/30 ¹ | 0/30 |
| **6.5**, 50 | 0/30 | 0/30 | 0/30 | 0/30 |
| **6.5**, 30 | **30/30** ("Làm vdiệcđi") | **18/30** ("Máy bayx a") | 0/30 | 0/30 |
| 6.5, Chrome "Tự động" (hybrid), 30 · 20 | 0/30 · 0/30 | 0/30 · — | — | — |
| **sau sửa**, 80 · 50 · 30 · 20 | 0/30 · 0/30 · 0/30 · 0/30 | 0/30 ×4 | 0/30 ×4 | 0/30 ×4 |
| sau sửa, Chrome "Tự động", 20 | 0/30 | 0/30 | 0/30 | — |

¹ Một lượt "tieengs việt nam" ngay sau khi app khác chiếm focus; không phải T2.

Vượt xa ngưỡng 0,5% ở nhịp nhanh, nên đã sửa (`EventSimulator.orderAfterPendingSends`,
gọi ở `EventHook` cho mọi keyDown vkey để đi thẳng). Từng bước, mỗi bước đo lại — ghi cả
bước hỏng để lần sau khỏi thử lại:

| Cách phát lại phím đã hoãn | 30 ms `lmaf` / `mayy` | 20 ms `lmaf` / `mayy` |
|---|---|---|
| Bản sao event HID, sau việc đã xếp | — / 4/30 | 0/30 / 7/30 |
| + đóng timestamp mới lúc phát | 3/30 / 4/30 | — |
| Dựng lại từ nguồn private của vkey | 0/30 / 6/30 | 0/30 / 4/30 |
| + hoãn cả keyUp (đã gỡ, không hơn) | — / 2/30 | — / 9/30 |
| + còn hoãn 20 ms sau khi hàng đợi rỗng | 0/30 / 0/30 | 0/30 / 2/30 |
| + chờ 50 ms | 0/30 / 1/30 | **6/30** / 1/30 |
| **+ phím chữ phát lại dạng "chỉ mang Unicode"** (chờ 50 ms) | **0/30 / 0/30** | **0/30 / 0/30** |
| + phím chữ phát lại đủ cặp down+up (bản cuối; cả 4 ca) | 0/30 ×4 | 0/30 ×4 |

Ba điều rút ra, cả ba trái với giả định ban đầu "cùng hàng đợi là đúng thứ tự":

1. Log `T2: hoãn phím` cho thấy phím đã được hoãn ở mọi lượt hỏng — vậy mà app vẫn nhận
   nó lẫn vào giữa chữ đang gõ lại. Thứ tự post không phải thứ tự app nhận.
2. Post là bất đồng bộ: hàng đợi rỗng chưa có nghĩa app đã nhận phím vừa post. Phím đi
   thẳng ngay sau đó vượt được ("Máy bay ax"). Nên còn hoãn thêm 50 ms sau khi rỗng
   (`drainGraceNanoseconds`); phím trong khoảng đó đi qua hàng đợi đang rỗng, phát ngay.
3. **Chrome đảo thứ tự giữa phím "chỉ mang Unicode"** (mã `unicodeOnly` + chuỗi — cách vkey
   phát chữ) **và phím có mã thật**, kể cả khi cùng nguồn, post sau: chờ 50 ms mà phát lại
   `i` bằng mã thật thì ra "Làm việc iđ". Phím chữ (chuỗi in được, không ⌘⌃⌥) vì thế được
   phát lại đúng dạng vkey phát chữ; Return, Tab, ⌫, mũi tên, phím tắt giữ mã và cờ.

Khoá bằng `KeyOrderingTests`: không có việc dở thì trả đúng event gốc; có việc dở thì
nuốt, phát lại sau việc đó theo đúng thứ tự, mang dấu `replayedKeyMarker` (`EventHook`
cho phím mang dấu này đi thẳng); phím chữ phát lại ở dạng "chỉ mang Unicode", phím khác
giữ mã. Đổi `drainGraceNanoseconds` hay dạng phát lại thì chạy lại bảng trên.

## Kết quả đã đo — backspace tái dùng một cặp CGEvent có bị gộp không (2026-12-10)

OpenKey PR #333 tạo event Backspace mới mỗi lần vì event tái dùng mang cùng timestamp.
`bscoalesce.swift` post N Backspace `.privateState` vào session tap (vkey bỏ qua) vào ô
đầy 40 ký tự trong Chrome hồ sơ tạm, đọc lại độ dài bằng CDP. N = 2, 3, 5, 8; nghỉ 0,
800, 2000 µs; tái dùng một cặp và tạo mới; 10 lượt mỗi ô.

| Ô | Tái dùng | Tạo mới |
|---|---|---|
| `<input>` | 0 phím mất / 540 | 0 / 540 |
| `contenteditable` | 0 / 540 | 0 / 540 |

⇒ Blink không gộp Backspace tái dùng. `EventSimulator.sendBackspace` giữ nguyên, miễn
trừ nhịp nghỉ của Plume/Messenger (`keepsCushionOnSmallDiffs`) giữ nguyên: lỗi gộp đã
ghi ở hai app đó chưa tái hiện được trên Chrome, và chưa đo trên chính hai app.

```bash
swiftc -O Tools/probe/bscoalesce.swift -o /tmp/bscoalesce
/tmp/bscoalesce <pid Chrome đo> Tools/probe/cdp.mjs 10 f1   # f3 = contenteditable
```

---

## Kết quả đã đo — GĐ3: thời gian callback của event tap (2026-12-11)

**Câu hỏi:** event tap của vkey là `defaultTap` đặt đầu hàng, nên mọi phím của cả máy chờ
callback chạy xong mới tới app. Mỗi keyDown, callback chụp AX đồng bộ (`Focused.snapshot`:
lấy phần tử focus rồi leo cây `role`/`parent` để biết ô web / hộp thoại / cửa sổ). Việc đó
tốn bao lâu, bao nhiêu message AX?

**Bộ đo** (`vkey/Platform/HotPathMeter.swift`, tắt mặc định, không ghi phím hay chữ):

```bash
defaults write dev.longht.vkey.dev debug-hot-path-meter -bool true   # rồi mở lại bản dev
notifyutil -p dev.longht.vkey.hotpath.reset
notifyutil -p dev.longht.vkey.hotpath.dump    # → /tmp/vkey-hotpath.txt
```

Bảng in thời gian callback (p50/p95/p99/max), thời gian riêng phần chụp focus, số message AX
gửi từ tap thread mỗi event, số lần macOS tắt tap, phân loại ô của từng keyDown, và số lần
phân loại ô hay trục NFC/NFD đổi GIỮA MỘT TỪ cùng app (điều kiện (f)(i) ở
`Focused.fieldKind`). Phím vkey tự phát / phát lại cũng đi qua tap; chúng đứng riêng một
dòng ("phím không do người", ~1 µs) để khỏi làm loãng số của phím người gõ.

**Cách đo:** `Tools/probe/hotpath_measure.sh` chạy `keyprobe order` với 8 lượt
`toio lmaf vieecj ddi hocj sibh mayy bay xa nguwowif vieetj nam ` (≈ 900 keyDown người gõ
mỗi ô), nhịp 50 ms, bản dev `-O` ký Apple Development, macOS 27, MacBook. "Trước" = `main`
`ba42052` + bộ đo; "sau" = thêm các tối ưu bên dưới. Hai bản đo liền nhau, cùng máy.

| Ô · chế độ | AX / phím trước → sau | p50 (ms) | p95 (ms) | max (ms) |
|---|---|---|---|---|
| Thanh địa chỉ Chrome, bật gõ | 20,9 → 2,4 | 7,47 → 0,90 | 23,7 → 6,2 | 112 → 11,6 |
| TextEdit, bật gõ, Smart Switch bật | 8,1 → 1,3 | 2,16 → 0,82 | 10,7 → 10,7 | 36 → 52 |
| TextEdit, bật gõ, Smart Switch tắt | 7,1 → 1,3 | 1,87 → 0,74 | 15,6 → 5,6 | 90 → 11 |
| TextEdit, tắt gõ, Smart Switch bật | 8,0 → 1,2 | 1,55 → 0,58 | 11,6 → 5,4 | 16,7 → 9,1 |
| TextEdit, tắt gõ, Smart Switch tắt | 7,0 → 0 | 1,08 → 0,31 | 6,2 → 0,59 | 10,0 → 2,0 |
| Ô `<input>` Chrome, Smart Switch bật | 2,2 → 1,2 | 0,96 → 0,70 | 8,2 → 6,3 | 15 → 14 |
| Ô `<input>` Chrome, Smart Switch tắt | 1,2 → 1,2 | 0,76 → 0,78 | 6,6 → 6,2 | 10 → 14 |

Chữ robot nhận giống hệt nhau trước/sau ở mọi ô (Chrome `<input>` 0/8 lệch so với
`--expect`). Tap không bị macOS tắt lần nào. Bốn ca T2 ở nhịp 30, Chrome "Từng phím", bản
sau: `lmaf vieecj ddi` 0/30, `mayy bay xa` 0/30, `push` 0/30, `tieengs vieetj nam` 1/150
(một lượt "Tiếng veệt nam" ở loạt đầu; hai loạt 60 sau đó 0/60, bản trước 0/60).

Điều rút ra:

1. **Cái giá nằm ở app đích, không ở vkey.** App trả lời AX trên chính main thread đang
   bận vẽ phím trước, nên một message có lúc chờ hàng mili giây. Thanh địa chỉ Chrome nằm
   sâu trong cây Views, leo tới nó mất ~20 message mỗi phím.
2. **Phân loại ô hầu như không đổi trong một từ.** ~5.600 keyDown người gõ ở bản trước:
   phân loại ô đổi giữa từ 0–4 lần mỗi ô (đều là `.windowField` ↔ `.unknown` do đọc hụt),
   trục NFC/NFD lật 0 lần ở loạt này (1 lần ở loạt thử đầu). Đây là số đầu tiên cho điều
   kiện (f)(i): F1 có thật nhưng hiếm.
3. **Ô `<input>` của Chrome luôn ra `.unknown`**: Chrome không trả phần tử focus cho AX
   hệ thống khi không có trình đọc màn hình, nên ở đó chỉ tốn 1–2 message.

Đã sửa (mỗi bước đo lại ở bảng trên):

- `Focused.snapshot` đệm kết quả leo cây theo DANH TÍNH phần tử focus (`CFEqual`), sống
  2 giây, chỉ đệm lần leo trọn vẹn, xoá ở mọi `FocusContextTracker.refreshAsync` (click,
  Tab/Return/Esc/mũi tên, phím ⌘). Mỗi phím vẫn hỏi AX phần tử đang focus — không có
  trạng thái theo từ, nên không phải chốt trục đã lùi ở mục (b)–(e).
- Smart Switch đọc bundle overlay từ snapshot vừa chụp thay vì hỏi phần tử focus lần hai.
- Không chụp AX cho phím có ⌘ / ⌃ / ⌥ (không phát chữ), và khi tắt gõ + tắt Smart Switch
  (`EventHook.needsKeystrokeSnapshot`).
- Các công tắc đọc mỗi event / mỗi lần xuống từ đi qua một `DefaultsDerivedCache`
  (`HotPathFlags`) thay vì `Defaults[...]`.

**Còn lại:** p95 TextEdit bật gõ ~10 ms và p99 omnibox ~8 ms là MỘT message
`kAXFocusedUIElement` chờ app bận. Muốn bớt nữa phải bỏ hẳn AX khỏi callback — dùng kết
quả phím trước cho phím này rồi làm mới ở nền. Đó là đổi thời điểm đo so với HEAD, đúng
loại thay đổi mục (e) của `Focused.fieldKind` cảnh báo; chỉ làm khi đo được phím đầu tiên
sinh dấu sau một lần đổi focus mà không có click / Tab / ⌘ vẫn đọc đúng ô. Chuyển tap sang
luồng riêng (như PHTV) không giúp: callback vẫn chờ AX như nhau.

## Kết quả đã đo — GĐ5: app chat thật và secure input (2026-12-11)

Đo bằng robot `keyprobe` trên vkey 6.6 cài sẵn. Bản dev `dev.longht.vkey.dev` không dùng
được: quyền Trợ năng của nó chuyển sang "từ chối" lúc 09:25 cùng ngày, trùng lúc phiên khác
build test với cùng bundle id. Tầng gửi phím của 6.6 trùng với `main` (GĐ3 không đụng nó).

### keyDown khi một app NỀN giữ secure input

Chrome hồ sơ tạm (`--user-data-dir=/tmp/vkey-probe-profile`): chèn `<input type=password>`
bằng CDP, focus nó, đưa Chrome lên trước rồi chuyển sang TextEdit. IORegistry báo
`kCGSSessionSecureInputPID` = pid Chrome suốt lúc TextEdit ở trước. Robot gõ `vieetj nam `
vào TextEdit:

| Tình huống | Chữ TextEdit nhận |
|---|---|
| Không ai giữ secure input | "Việt Nam " 3/3 |
| Chrome nền giữ ô mật khẩu | "Vieetj nam " 3/3 — vkey không thấy phím nào |

⇒ **Khi một app nền giữ secure input, event tap không nhận keyDown, vkey không gõ được ở
BẤT KỲ app nào.** Nhánh "app nền giữ thì gõ tiếp" của `resolveSecureInput` không có tác
dụng; dòng cảnh báo trong menu là thứ duy nhất người dùng có. Thêm một điều: xoá ô mật khẩu
bằng JS (`blur()` + `remove()`) KHÔNG làm Chrome nhả — chỉ tắt tiến trình Chrome mới nhả.

### T2 trên app "Từng phím" thật (Zalo, Telegram)

Chỉ gõ vào chat với chính mình: Zalo "My Documents", Telegram "Saved Messages". Không phím
Return nào được gửi, nên không có tin nhắn nào đi. `keyprobe order --guard` kiểm trước mỗi
lượt rằng ô đang focus là ô soạn TRỐNG; đầu mỗi ca kịch bản còn kiểm tên cuộc chat qua AX.
Đọc lại bằng `AXValue` (Zalo cần `keyprobe axon` để bật cây AX của Electron). Mỗi ca 100
lượt, nhịp 30 ms, vkey 6.6.

| App · chế độ gửi | `lam viec di` (đối chứng, không dấu) | `lmaf vieecj ddi` | `tieengs vieetj nam` | `mayy bay xa` | `push` |
|---|---|---|---|---|---|
| Zalo · Từng phím (mặc định) | 0/100 | 9/160 | 3/230 | 1/130 | 0/100 |
| Zalo · Nhanh | — | 0/134 | 0/129 | 0/100 | — |
| Zalo · Có nhịp nghỉ | — | 2/100 | — | — | — |
| Telegram · Từng phím (mặc định) | 0/100 | 5/100 | 0/100 | 14/100 | 0/91 |
| Telegram · Nhanh | — | 1/100 | — | 0/100 | — |

Chỉ đếm lỗi ĐẢO CHỖ ("máy bay ax", "làdm việcđi", "tiế ngviệt nam"). Các lượt ra chuỗi rỗng
hay cụt ("lmaf việc", "mayy") là robot đọc lại lúc app chưa vẽ xong hoặc AX trả hụt; chúng
có ở cả hai chế độ và không tính (`push` ở Telegram: 9 lượt đọc rỗng, bỏ khỏi mẫu). Mẫu số
gộp các lượt 30 và 100 lượt cùng điều kiện. Zalo nhịp 50 ms, Từng phím, `lmaf vieecj ddi`: 1/30
và 2/100.

Điều rút ra:

1. **Ở Zalo và Telegram, "Từng phím" là chế độ TỆ nhất cho T2**, ngược với lý do nó được
   chọn. Bản sửa T2 (giữ phím đến sau cho tới khi lệnh thay chữ gửi xong) đủ cho Chrome đặt
   "Từng phím", nhưng chưa đủ ở hai app này: chúng xử lý phím không đồng bộ, và chuỗi
   backspace + chữ gửi từng phím kéo dài cửa sổ để phím sau chen vào. "Nhanh" gửi gọn một
   lần nên gần như hết lỗi.
2. Zalo vào bảng "Từng phím" từ 4.25 theo suy luận "cùng nhóm với Telegram", chưa từng đo.
   Đổi mặc định của Zalo / Telegram sang "Nhanh" là việc tiếp theo hợp lý, nhưng phải đo
   thêm các ca chữ mất / thừa đã từng gặp ở app Electron (`veef`, `dowr`, `fix`, `chuws`,
   xoá bằng ⌫ giữa từ) ở chế độ "Nhanh" trước khi đổi.
3. Zalo lưu chữ dạng NFD và xoá theo scalar: 9 Backspace cho "việt nam " (11 scalar) còn sót
   "vi". Đúng với trục NFD vkey đang dùng cho Zalo.

### Zalo / Telegram "Nhanh" với các ca từng mất chữ (6.7, 2026-12-11)

Bản dev (`main` sau `1488195`), cùng cách đo như trên, nhịp 30 ms. `⌫` trong `--text` là
một phím Backspace (thêm vào `keyprobe` đợt này). Kịch bản `veef dowr fix chuws⌫s
vieetj⌫⌫tj dduwowcj⌫j` → "về dở fix chứ việt được" gồm các ca từng mất / thừa chữ ở app
Electron và ⌫ giữa từ (⌫ bỏ phím vừa gõ, gõ lại phím đó). Thêm ca "gửi", lý do cũ của
Telegram vào "Từng phím": `guwir tin nhawns gaaps ddi` → "gửi tin nhắn gấp đi".

| App · chế độ gửi | ca mất chữ | "gửi" |
|---|---|---|
| Zalo · Nhanh | 0/100 | 0/40 |
| Zalo · Từng phím | 0/50 | — |
| Telegram · Nhanh | 0/100 | 0/60 |
| Telegram · Từng phím | 1/50 (đảo chỗ "việ tđược") | — |

Không lượt nào mất hay thừa chữ ở cả hai chế độ. Cộng với bảng T2 ở trên ("Từng phím"
đảo chỗ nhiều nhất ở hai app này), 6.7 đổi mặc định của Zalo và Telegram sang "Nhanh"
(`.batch`). Người dùng vẫn chọn lại "Từng phím" theo app trong Cài đặt được. Bẫy đo: cửa
sổ cuộc gọi Zalo (`com.vng.zalo.zalocall`) bật lên cướp focus, `--guard` dừng đúng lúc.

### Plume, TextEdit, hộp thoại Lưu (2026-12-11, bản dev sau 6.7)

Robot `keyprobe order --pid` (từ đợt này chốt app đích ở MỖI phím, không chỉ đầu lượt: một
lượt đo Plume đọc lại ra chữ của Terminal vì người dùng bấm sang Terminal giữa lượt).

**TextEdit, "Sửa chính tả tự động" của macOS** (`toio lmaf vieecj ddi` → "Tôi làm việc đi",
30 ms): bật 2/14 lệch ("Tôi àm việc đi", "Tôi làm việc dì"), tắt 0/20. Lỗi cũ GĐ3 là do tự
sửa của macOS chen vào lần thay chữ, không phải vkey; tắt mục đó trong menu Sửa → Chính tả
và ngữ pháp là hết.

**Hộp thoại Lưu (sheet của TextEdit), ô tên tệp** — lỗi GĐ3 "gõ lại sau khi xoá ra thô" không
tái hiện: `vieetj nam` 0/10 (30 ms), đối chứng `tin nhan` 0/20, `tieengs vieetj` 0/20 (80 ms).
Một lượt trước đó `tieengs vieetj` 2/10 ra "iếng việt" (mất `t` đầu), đo lại không thấy.

**Plume** (cuộc chat chủ nhà mở sẵn; không Return nào được gửi):

| Kịch bản · chế độ · nhịp | lệch | chữ lỗi |
|---|---|---|
| ca mất chữ · Từng phím · 30 ms | 5/30 | "veef dở…" ×2, "fixvchuws", 2 đọc cụt |
| `lmaf vieecj ddi` · Từng phím · 30 ms | 0/24 | — |
| `ddeer laij guwir tin` · Từng phím · 30 ms | 2/30 | "gvwir", 1 đọc cụt |
| ca mất chữ · Từng phím · 80 ms | 2/20 + 2/20 | "dduuiwowcj", "đượđđể", 2 đọc cụt |
| ca mất chữ + `ddeer` · Nhanh · 80 ms | 1/19 | "chưứ" (lượt còn lại là lượt bị cướp focus) |
| ca mất chữ + `ddeer` · Có nhịp nghỉ · 80 ms | 2/20 | "vệt", "vềdở" |

Không chế độ nào sạch, và lỗi lẫn cả phím chưa gõ ("gvwir", "dduuiwowcj"): giống ô soạn của
Plume (Lexical trong WKWebView) xử lý lệnh thay chữ sai hơn là vkey gửi sai. Giữ "Từng phím".
Hướng tiếp: đo trong chính mã Plume (log phía Lexical) thay vì đổi vkey.

### Chưa đo được bằng robot

- **Plume / Messenger**: Plume chỉ hiện bong bóng các cuộc chat với người thật, Messenger
  không có ô "chat với chính mình" nhận ra được qua AX. Gõ thử sẽ hiện "đang soạn tin" cho
  người kia. Cần chủ nhà mở một cuộc chat an toàn rồi để robot chạy (Plume đã đo như vậy
  ngày 2026-12-11, mục trên).
- **Claude**: ô soạn của app Claude có thể là ô lệnh của chính phiên đang chạy; không gõ.

### Bẫy khi đo

- Phiên khác chạy `xcodebuild test` thì app chủ test (`dev.longht.vkey.dev`, chưa có quyền
  Trợ năng) bật cửa sổ giới thiệu và cướp focus: robot dừng ở `--guard`, `runner` nối tiếp.
- Đổi app bằng System Events làm Zalo / Telegram mất focus ô soạn: phải bấm lại vào ô.

## Kết quả đã đo — GĐ6: bộ nhớ từ điển và thời gian khởi động (2026-12-11)

**Câu hỏi:** vkey 6.6 chạy có footprint 41–52 MB, trong đó Malloc Small 25–32 MB. Bảng từ
điển nào chiếm bao nhiêu? Ngưỡng sửa: chỉ đổi cấu trúc bảng nào chiếm trên 5 MB, và kết
quả tra phải giữ nguyên.

**Cách đo:**

1. Bộ đo tự chọn `MemoryFootprintMeasurementTests`. Mỗi bảng dựng lại từ tệp và giữ sống
   trong lúc đo. Số đo là chênh lệch `malloc_zone_statistics(nil).size_in_use` trước và sau
   (byte heap đang dùng, gồm phần dư của khối malloc), lấy trung vị của 3 lần. Gói cập nhật
   và thống kê của máy được chép vào thư mục tạm rồi mới đọc. Báo cáo ra
   `/tmp/vkey-memory-measure.txt`.

   ```bash
   TEST_RUNNER_VKEY_MEASURE=1 xcodebuild -project vkey.xcodeproj -scheme vkey \
     -destination 'platform=macOS' -derivedDataPath /tmp/vkey-dd-gd6 \
     -only-testing:vkeyTests/MemoryFootprintMeasurementTests test
   ```

2. `heap -sortBySize <pid>` và `footprint <pid>` trên app thật để đối chiếu.
3. Mốc khởi động (`vkey/App/StartupTrace.swift`):
   - Mỗi bước nạp ghi một khoảng `OSSignposter` (subsystem `dev.longht.vkey`, category
     `startup`) và một dòng log, gồm thời gian của bước và số mili giây tính từ lúc tiến
     trình mở (kernel `p_starttime`).
   - Xem bằng lệnh:

     ```bash
     log stream --level info --predicate 'subsystem == "dev.longht.vkey" AND category == "startup"'
     ```

   - Đo trên bản Release ký Apple Development (bundle `dev.longht.vkey.dev`, đặt sẵn tắt gõ
     và tắt Smart Switch). Mỗi bản mở 5 lần, lần nào cũng đọc `footprint` sau 8 giây.

**Heap theo bảng** (bộ đo trên, máy có gói cập nhật v13 cùng thống kê thật; số trước/sau
đo cùng ngày, cùng máy):

Cột "Sau" là đường mặc định của app: bảng cụm ánh xạ từ `autocorrect-phrases.bin`. Trong ngoặc là
bảng gọn dựng từ `.txt` (đường dự phòng).

| Bảng | Mục | Trước (KB) | Sau (KB) |
|---|---|---|---|
| `AutocorrectDictionary`: tần suất âm tiết | 8,8 nghìn | 510 | 400 |
| `AutocorrectDictionary`: cụm + tiền tố | 77.534 cụm, 30.120 tiền tố | **6.120** | **≈ 0** (2.544) |
| ↳ `phrases [String: Int]` (cũ, dựng riêng) | 77.534 (14.019 khoá > 15 byte) | 3.974 | — |
| ↳ `prefixes Set<String>` (cũ, dựng riêng) | 30.120 | 1.206 | — |
| `BigramTable` (chép `.bin` ra mảng + chỉ mục `[String: Int]`) | 451.705 cặp | 1.841 | 1.842 |
| **`AutocorrectDictionary` cộng lại** | | **8.471** | **≈ 2.240** (4.786) |
| `LexiconManager` (snapshot đủ, gói) | | 1.617 | 1.617 |
| ↳ `SyllableIndex` (gói vn + keep) | 8.793 âm tiết | 1.072 | — |
| ↳ `vnCanonicalKeys` | 8.710 | 544 | — |
| ↳ `vnLexicon` / `enLexicon` (mỗi bảng) | 8.793 / 10.960 | 272 | — |
| `EnVnReference` (`en_vn_mapping`) | 3.019 | 112 | 112 |
| `SuggestionService` (bảng gập dấu) | | 432 | 432 |
| Thống kê: tuần hiện tại / `MeaningfulUsageModel` | — / 7,5 nghìn | 164 / 594 | 161 / 591 |
| `PersonalUsage` | 3,5 nghìn | 387 | 383 |
| Tiếng Anh nhúng `english-common.txt` (chỉ khi không có gói) | 10.948 | 272 | 272 |
| Giải mã `lexicon-update.json` (đỉnh tạm, thả sau `reload`) | 446 KB | 673 | 692 |

Chỉ có cặp cụm + tiền tố vượt ngưỡng 5 MB. Các bảng khác đều dưới 2 MB nên giữ nguyên:
`BigramTable` nằm trong VKeyCore, thuộc phần việc của GĐ4.

**Đối chiếu trên app thật** (`heap -sortBySize`, 6.6 đang chạy, footprint 41,7 MB):
- Heap tổng là 21,9 MB.
- `_DictionaryStorage<String, Int>` 4,5 MB (21 khối) và `_SetStorage<String>` 4,1 MB (54 khối),
  cộng `StringStorage` 1,3 MB (20.553 chuỗi). Từ điển chiếm khoảng một nửa heap.
- Phần Malloc Small còn lại là AppKit, SwiftUI và khoảng trống phân mảnh.

**Đã sửa, hai bước:**

1. `CompactPhraseTable` thay cặp `[String: Int]` + `Set<String>`:
   - Một blob UTF-8 chứa mọi khoá cụm, cộng hai bảng băm địa chỉ mở `UInt32`. Tiền tố trỏ thẳng
     vào blob, không chép chuỗi. Từ 6,1 xuống 2,5 MB heap.
   - Riêng bước này làm Debug chậm đi: warmUp +12,8%, `hotLookups` +2,9%. Ở `-Onone`, mã con trỏ
     viết tay chậm hơn `Dictionary` của thư viện chuẩn (vốn đã tối ưu) khoảng 45% mỗi lần tra.
2. Bảng dựng sẵn và gói tối ưu:
   - **Tệp dựng sẵn `vkey/Resources/autocorrect-phrases.bin`** (2,5 MB): chính các mảng của bảng,
     ánh xạ chỉ đọc bằng `mmap`, nên mở app không còn bước dựng. Trang sạch của tệp không tính
     vào heap lẫn footprint.
   - Phần đầu tệp ghi kích thước và SHA-256 của `autocorrect-phrases.txt`. Lúc chạy, nếu kích
     thước `.txt` lệch, hoặc tệp thiếu, hỏng hay có chỉ số vượt mảng, app ghi log rồi dựng từ
     `.txt`.
   - `CompactPhraseTableTests.testBundledBinaryMatchesText` hỏng khi `.bin` cũ hơn `.txt`;
     đặt `TEST_RUNNER_VKEY_UPDATE_PHRASE_BIN=1` thì test sinh lại tệp. `Tools/release_build.sh`
     dừng khi SHA-256 lệch.
   - **Gói cục bộ `Packages/VKeyPhraseTable`**, luôn biên dịch `-O` (`unsafeFlags`), nên ở Debug
     bảng cũng tra nhanh hơn `Dictionary`.
   - `CompactPhraseTableTests` đối chiếu cả bảng dựng lẫn bảng ánh xạ với bản `Dictionary`/`Set`
     cũ: mọi cụm, mọi tiền tố, 50.000 tổ hợp ngẫu nhiên và các biến thể. Test còn kiểm tệp cụt,
     sai magic hoặc phiên bản, lệch kích thước, chỉ số vượt mảng.

**Tốc độ bảng cụm ở Debug** (A/B cùng tiến trình, `testPhraseTableSpeedAB`, trung vị):

| | Bảng cũ | Bảng gọn `-Onone` (bước 1) | Gói `-O` (bước 2) |
|---|---|---|---|
| Dựng từ `.txt` | 30–31 ms | 45 ms | 15 ms |
| Một lần tra (khoá chuẩn ASCII) | 75–77 ns | 114 ns | 56 ns (bảng ánh xạ cũng 56) |

**`LatencyBenchmarkTests` (Debug)**, 8 vòng xen kẽ với `main`, trung vị:

| Mục | `main` | Bước 1 | Bước 2 |
|---|---|---|---|
| `autocorrectDictionary warmUp` | 120–124 ms | +12,8% | **50,1 ms (−58%)** |
| `dictionary hotLookups` | 4,08 µs | +2,9% | −0,2% |
| `typoRanking` (8 ca) | — | +0,2 … +2,2% | −1,6 … +1,2% |
| Các mục còn lại | — | −1,3 … +1,0% | −2,0 … +0,4% |

XCTest ở cấu hình Release không chạy được (app chủ của test treo trước khi nối với bộ chạy
test). Vì vậy số Release lấy từ mốc khởi động bên dưới.

**Khởi động và footprint, app Release ký Apple Development**, 5 lần mở mỗi bản, cùng máy, liền nhau:

| | Trước (6.6 + mốc đo) | Bước 1 | Bước 2 |
|---|---|---|---|
| `autocorrect-dictionary` (nạp từ điển tự sửa) | 20,7–23,9 ms, trung vị 22,9 | trung vị 17,1 | **4,6–5,3 ms, trung vị 4,7** |
| `warm-up` (cả khối nạp nền) | 32,7–37,0 ms | — | 19,2–26,8 ms |
| Từ điển sẵn sàng, tính từ lúc mở tiến trình | +282 … +378 ms | +291 … +413 ms | +278 … +362 ms (một lần +796) |
| Footprint 8 giây sau khi mở | 45–48 MB | 43–44 MB | **39–42 MB** |

Phần lớn ~300 ms trước khi từ điển sẵn sàng là khởi động app: khối nạp nền chỉ bắt đầu sau
`applicationDidFinishLaunching`, còn bản thân việc nạp giờ chỉ khoảng 20 ms. Lần +796 ms là do
`lexicon-reload` bắt đầu muộn (+547 ms), không phải do nạp chậm.

**Kết quả tra không đổi:** ba bộ đo tự sửa (phrase, synthetic, real text) chạy trên `main` và
trên nhánh này. `/tmp/vkey-typo-synth-cases.tsv` (28.291 dòng) và `/tmp/vkey-typo-real-cases.tsv`
(32.667 dòng) trùng từng byte.

**Sau lượt rà bước 1:** tệp có dòng mà không có cụm 2–4 âm tiết hợp lệ nào làm tra tiền tố đọc
con trỏ rỗng. Mảng rỗng giờ luôn có con trỏ `nil` và hai hàm tra kiểm trước khi đọc;
`testFileWithoutValidPhrasesIsEmptyNotCrash` giữ ca này.

**Sau lượt rà bước 2:** chỉ so số ô băm với số mục là chưa đủ. Một tệp hỏng có mọi ô khác 0 (giá
trị vẫn trong biên) làm vòng dò lặp mãi khi tra khoá vắng mặt, ngay trên luồng event tap. Giờ
bước kiểm đếm số ô khác 0, phải đúng bằng số mục; `testRejectsMissingCorruptOrStaleFile` giữ ca
"không còn ô trống" và "thiếu ô".

## Còn phải đo

- **Screen Sharing với bộ gõ ở cả hai đầu** — *hoãn: từ 2026-12-05 chỉ còn một
  máy (Mac Studio đã thôi dùng), đo lại khi có máy thứ hai.* Từ bản sau 4.34, vkey ở máy ĐIỀU
  KHIỂN tự đứng ngoài trong cửa sổ Screen Sharing
  (`EventHook.remoteDesktopViewerBundles`), nên ca này chỉ còn xảy ra khi người
  dùng đặt Screen Sharing là "Tiếng Việt" trong Smart Switch, hoặc máy điều
  khiển chạy bộ gõ khác. Sau 4.35 máy điều khiển còn bỏ qua phím tắt đổi V/E
  trong cửa sổ đó, và máy được điều khiển không đọc Shift từ HID khi phím gần
  nhất đến từ xa — cả hai chưa thử trên máy thật: giữ Shift gõ `VIET` ngay sau
  khi vkey ở máy được điều khiển khởi động lại, xem có ra chữ hoa không. Phép đo
  vẫn cần: MacBook gõ `vieetj` vào cửa sổ
  Screen Sharing, trên Mac Studio ghi bằng `evlog` (sửa chốt bundle cho app
  đang nhận phím): event đến mang mã phím gì, chuỗi Unicode gì.
  `EventHook.isPrecomposedRemoteText` giả định chuỗi Unicode của event gốc được
  giữ nguyên qua đường truyền — chưa có số nào đỡ cho giả định đó.
- **T2 trên Slack, Discord, Claude, terminal thật** — Zalo và Telegram đã đo (mục GĐ5).
- **Backspace bị gộp ở Plume / Messenger** — không tái hiện trên Blink (mục trên).
  Đo trên chính hai app trước khi gỡ miễn trừ `keepsCushionOnSmallDiffs`.
- **Ô chứa chữ không do vkey phát ra** (dán vào / app tự điền) — ca duy nhất mà
  bất biến v4.15 không phủ.
- **Chữ cái thứ hai đầu câu có thật bị viết hoa trên BÀN PHÍM THẬT hay không** —
  lỗi gốc mà `hardwareShiftDown` đi vá, chưa tái hiện được bằng event tổng hợp.
  Phép đo: `/tmp/evlog com.apple.TextEdit 10`, rồi gõ TAY `ok. viet` vào
  TextEdit, xem event HID sau chữ hoa tổng hợp có `SHIFT` không. Có → cờ đang
  giữ đúng việc; không → cờ vá một thứ không tồn tại và nên gỡ.
- **Messenger bản Electron** — chưa cài trên máy đo. Plume đã đo (mục "Plume, TextEdit, hộp
  thoại Lưu").
- **Spotlight**: robot không mở được Spotlight trên macOS 27 (⌘Space qua System Events không
  tác dụng, `open Spotlight.app` bị launchd từ chối). Thử tay: ⌘Space, gõ `vieetj nam`.
