<h1>
  <img src="images/vkey-icon.png?v=50000" alt="vkey logo" width="56" style="vertical-align: middle;">
  &nbsp;vkey
</h1>

Bộ gõ tiếng Việt native cho macOS — app menu bar nhỏ gọn, Telex & VNI, macOS 14+.

![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)
![Data: CC BY-SA 4.0](https://img.shields.io/badge/Data-CC%20BY--SA%204.0-orange.svg)

**Phiên bản hiện tại: [6.12](CHANGELOG.md)** — app và DMG đã ký Developer ID và được Apple xác thực (notarized) · 941 test đạt, 8 bỏ qua · [Tải bản mới nhất](../../releases/latest)

## Mới ở v6.12

- **Tự sửa phím thừa cạnh phím vừa gõ** — nhận và bỏ phím gõ trượt nằm ngay sau phím định gõ (`thjam` → "tham", `xinm` → "xin", `luisc` → "lúc", `lkusc` → "lúc"), vẫn giữ nguyên chữ viết tắt thật (`gvien`, `mng`). Trên ~20.500 ca câu báo chí có lỗi: thêm **+177 ca sửa đúng** (15.673 đúng, 353 sai); câu gõ đúng giữ nguyên.
- **Giữ chữ cố ý gõ đúp phím dấu** — nâng ngưỡng thoát dấu nên các chữ ngắn như `nass` ("nas") không còn bị tự sửa thành "ná".
- **Tự sửa nhanh hơn 10–14%** — tra cứu phím kề QWERTY bằng bảng bit ASCII, giảm độ trễ lúc kết từ mà không đổi kết quả.
- **Nhẹ RAM hơn sau khi đóng Cài đặt** — chỉ dựng cây giao diện Cài đặt khi cửa sổ đang mở để trả lại bộ nhớ khi đóng.

## Mới ở v6.11

- **Gõ VNI và Telex chuẩn xác hơn** — VNI không còn nhận nhầm phím thanh Telex (`thfi`, `dsan`) hay bật `đ` giữa từ tiếng Anh (`address` giữ nguyên, không thành "ađress"); `tuoww`/`tuo77` huỷ đúng dấu móc; ⌫ dựng lại từ giữ đúng kiểu đặt dấu cũ (`hòan`); gõ tắt kiểu UniKey (`fai`, `jf`) chạy độc lập; macro VNI có số (`d9c`) bung được; hoàn thiện bảng vần hợp lệ.
- **Sao lưu, khôi phục và thống kê đáng tin cậy hơn** — sửa lỗi Xuất/Nhập dữ liệu ở tab Thống kê & Sao lưu (tệp JSON xuất ra nhập lại được ngay, giữ đầy đủ các tuần đã đóng và sổ lỗi gõ, đồng bộ ngay cài đặt ứng dụng); không còn làm khựng giao diện khi tính đề xuất từ điển cá nhân hay mở tab Thống kê.
- **Ổn định hơn khi chuyển ứng dụng và gõ nhiều bộ gõ** — Smart Switch không tự bật lại tiếng Việt giữa bộ gõ ngôn ngữ khác; chặn từ điển cá nhân hoạt động nhất quán trên mọi đường kiểm; sửa race ở HUD nổi, theo dõi ô nhập liệu và giảm gọi Trợ năng thừa trên đường gửi phím.
- **Tự sửa chặt chẽ hơn, ít sửa sai hơn** — chuẩn hoá chữ hoa đầu và VIẾT HOA toàn từ (`"Ddang"`, `"Ttooi"`, `"CUẨ"`, `"NHUYỆN"`); sửa ngược xét lại chính xác hơn cho chữ đã tự sửa bằng phím kề / bỏ phím (`ngồi bên nhau`, `nghỉ học`, `thêm tin`); trên ~20.500 ca câu báo chí có lỗi: sửa đúng **75,4%** (VNI 78,5% → 78,7%), sửa sai **357 → 352** ca; câu gõ đúng giữ nguyên.

## Mới ở v6.10

- **Sổ lỗi gõ cá nhân** — vkey nhớ qua nhiều tuần chữ nó đã sửa, chữ nó bỏ sót mà bạn xoá gõ lại, và chữ bạn ⌫ hoàn tác. Lỗi bạn hay gõ (đã xác nhận ≥ 3 lần, có ít nhất một lần bạn tự gõ lại, chưa bị hoàn tác) được sửa ngay. Xem ở tab Thống kê, mục "Sổ lỗi gõ"; chỉ lưu trên máy, theo công tắc thống kê.
- **Tự sửa đúng hơn, sửa sai ít hơn** — gõ lặp phím kèm quên dấu hay sót chữ (`gia ddinnh` → "gia đình", `kinh dannh` → "kinh doanh"), đảo hai phím (`anof` → "nào"), phím thừa cạnh phím dấu (`người bansd` → "bán"); từ sau giúp sửa lại chữ vừa tự sửa (`laixx suaats` → "lãi suất"). Trên ~20.500 ca câu báo chí có lỗi: sửa đúng 72,2% → 75,3%, sửa sai 533 → 357 ca.
- **Không đoán bừa** tiếng lóng đuôi `k` (`hok`, `thik`), chữ cố ý gõ đúp phím dấu (`poss`), viết tắt kỹ thuật (`ocr` không còn thành "cỏ").

## Mới ở v6.9

- **Tự sửa ít sửa sai hơn** — gõ lặp phím mà quên dấu (`mmay` định gõ "máy") không còn bị sửa một nửa khi bản có dấu hợp ngữ cảnh hơn hẳn: vkey để nguyên, từ sau vẫn sửa ngược được (`mayy bay` → "máy bay"). Hai phím giống nhau liền nhau cũng được hiểu là gõ trượt phím kề (`cô niis` → "nói", trước: "ní"); gõ sót một chữ không còn bị sửa sai (`săn cim` không còn thành "kim"). Trên 2.000 câu báo chí: sửa đúng 68,4% → 69,4%, sửa sai 3,6% → 2,9%; riêng lỗi kép sửa sai 11,3% → 8,6%.
- Vài chữ chỉ gõ lặp phím ở đầu câu (`mayy`: "may" hay "máy") nay để nguyên phím thô, chờ từ sau sửa ngược hoặc bạn tự sửa.

## Mới ở v6.8

- **Tự sửa được nhiều chữ gõ nhầm hơn** — chữ gõ nhầm chỉ có một cách sửa hợp lý nay được sửa dù không thành cụm với từ trước: `ông quewe` → "quê", `bị đưa đến labgf` → "làng", `cho hùng thấy khac` → "khác". Chữ đầu câu được sửa ngược khi gõ từ sau (`molwis veef` → "mới về"). Trên 2.000 câu báo chí: sửa đúng 59,9% → 68,4%, bỏ sót 36,5% → 28,0%, tỉ lệ sửa sai giữ 3,6%.
- **Báo khi phím bị chặn** — khi một app khác (ví dụ Chrome chạy nền còn để focus trong ô mật khẩu) giữ chế độ nhập an toàn, macOS không chuyển phím nào cho vkey. Nay vkey hiện thông báo nổi nêu tên app đó và cách gỡ, thay vì chỉ một dòng cảnh báo trong menu.

## Mới ở v6.7

- **Tự sửa bớt sai trên câu thật** — lỗi kép (gõ lặp phím và quên dấu) không còn bị sửa một nửa: `cũng noii` không còn thành "noi", `gặp bba` để nguyên thay vì đoán "ba"; bản có dấu hay đi sau từ trước thì sửa luôn (`kẻ qquaay` → "quấy"). Thiếu `h` sau `k` sửa theo ngữ cảnh (`tôi koong` → "không"). Đo trên 2.000 câu báo chí: sửa đúng 54,4% → 59,9%, sửa sai 9,0% → 3,6%.
- **Không mất phím khi gõ lại phím dấu** — `ootoo` ra đúng phím đã gõ thay vì "ôt"; từ tiếng Anh đang hiện nguyên phím gõ thêm phím huỷ dấu cũng không mất phím (`totoo`, `seee`).
- **Zalo, Telegram gửi chữ "Nhanh"** — đo bằng robot gõ, chế độ "Từng phím" để phím gõ tiếp chen vào giữa lệnh thay chữ ("máy bay ax"); "Nhanh" không đảo chỗ, không mất chữ ở các ca từng lỗi (`veef`, `chuws`, ⌫ giữa từ, "gửi").
- **Nhẹ và nhanh hơn** — vkey bớt hỏi Trợ năng mỗi phím (thanh địa chỉ Chrome 21 → 2,4 câu hỏi, giữ phím trung vị 7,5 → 0,9 ms); từ điển cụm dựng sẵn và ánh xạ vào bộ nhớ, footprint 45–48 → 39–42 MB.

## Mới ở v6.6

- **Tự sửa theo cặp âm tiết trên Wikipedia** — vkey biết hai âm tiết nào hay đứng cạnh nhau (451.705 cặp đếm trên Wikipedia tiếng Việt, chỉ nhúng số đếm), nên sửa được lỗi kép ở hư từ dù cặp không có trong từ điển cụm: `tôi khongg` → "không". Hai cụm cùng có trong từ điển được phân định khi một cụm hầu như không ai viết: `dann số` → "dân số". Cặp yếu thì vkey không đoán.
- **Gõ nhanh không còn lẫn chữ ở app gửi "Từng phím"** (Zalo, Slack, Discord, Telegram, Claude, Messenger, terminal) — gõ tiếp ngay sau một lần tự sửa hay sửa ngược, phím mới không còn rơi vào giữa từ đang được gõ lại (`lmaf vieecj ddi` gõ 30 ms/phím từng ra "Làm vdiệcđi"). Đo bằng robot gõ: 0 lệch ở mọi nhịp 80–20 ms.
- **Đo trên câu thật** — bộ đo mới trên 2.000 câu báo chí: sửa đúng 49,1% → 54,4%, sửa sai 10,5% → 9,0%; câu gõ đúng không bị đổi thêm chữ nào.

## Mới ở v6.5

- **Sửa từ gõ thiếu một chữ và lỗi kép** — khi chữ sửa ghép trọn cụm với từ trước: `con nguowf` → "người", `sinh hcj` → "học", `con ngguoif` → "người" (thừa g, quên dấu móc), `mô tta` → "tả". Hai cụm cùng hợp lệ (lịch sử / lịch sự) thì vẫn giữ nguyên; dấu bạn đã gõ không bị đổi.
- **Mọi cách sửa được xếp hạng chung** — bỏ phím, đảo phím, thêm dấu, phím kề, thiếu chữ cùng so trên cụm từ; chữ trùng từ tiếng Anh được sửa khi chỉ thiếu một phím dấu và ghép trọn cụm sau chữ Việt (`cuộc hop` → "họp"), trừ danh sách khôi phục tiếng Anh tức thì.
- **Không đọc nhầm chữ viết tắt khi chat** — `hqua`, `mng`, `tgian`, `lquan`, `nma` giữ nguyên sau chữ Việt.
- **Sửa ngược thông minh hơn** — xét lại cả từ trước mà vkey vừa tự sửa (`daa toocj` → "dân tộc", `mayy bay` → "máy bay"); ⌫ ngay sau chỉ từ chối bước sửa ngược. Xếp hạng nhanh gấp đôi (~2,4 ms mỗi từ hỏng ở bản Debug, chỉ chạy lúc xuống từ).

## Mới ở v6.4

- **Tự sửa chữ có thật theo thói quen cá nhân** — khi bạn gõ lệch một phím ra chữ có thật nhưng lạc cụm (`tương tuwju` → "tựu"), vkey sửa về cụm quen dùng ("tương tự") nếu giữ nguyên dấu thanh/mũ/móc/đ và bạn hay gõ cụm đó (≥ 3 lần). Công tắc mới trong Chính tả › Tự sửa, bật mặc định.
- **Hoàn tác ⌫ thông minh hơn** — phải ⌫ hai lần cùng chữ mới ghi vào "Chữ không tự sửa" (tránh lỡ chặn vĩnh viễn lỗi lặp phím như `suuwar`), đồng thời hồi tiếp âm trực tiếp vào mô hình thói quen để lần sau sửa đúng ý bạn hơn.
- **Từ điển Việt–Anh làm sạch & nhúng dự phòng offline** — bổ sung 5.283 từ ghép hiện đại từ Wiktionary (Kaikki) + `UD_Vietnamese-VTB`, lọc bài bot Wikipedia và khử trùng dấu cũ/mới (`77.534` cụm duy nhất); lọc tiếng Anh bằng SCOWL + Open English WordNet + `wordfreq` (`10.948` từ sạch, nhúng sẵn dự phòng offline) và đồng nhất tra cứu dấu thanh kiểu cũ/mới (`hòa` ≡ `hoà`, `khỏe` ≡ `khoẻ`).
- **Thống kê từ có nghĩa chính xác & tải từ điển nhanh hơn ~2,8×** — ghi nhận đủ âm tiết Việt không dấu và từ Anh thuần, phân đoạn cụm theo ranh giới mệnh đề/câu/Enter, ẩn cụm thuần hư từ (`là một`, `out of`…), và tối ưu nạp/tra cứu không khoá trên đường gõ phím.

## Mới ở v6.3

- **Tự sửa theo cụm từ** — vkey gom các từ vừa gõ thành cụm 2–4 âm tiết rồi chọn cách sửa ghép tiếp được với cụm: `hocj sibh gioi` → "học sinh giỏi". Từ điển cụm thêm thành ngữ 4 âm tiết và cụm hay đi với nhau, kèm tần suất đếm trên Wikipedia tiếng Việt.
- **Sửa thêm ba loại lỗi gõ** — phụ âm đầu sai chính tả (`kais` → "cái", `ngir` → "nghỉ"); quên một phím dấu và gõ nhầm phím bên cạnh, hai loại này chỉ sửa khi ghép đúng cụm với từ trước (`con nguoif` → "con người").
- **Sửa cả từ trước gõ hỏng khi từ sau làm rõ cụm** — `lmaf vieecj` → "làm việc"; ⌫ ngay sau trả lại cả hai từ như đã gõ.
- Hai công tắc mới trong tab Chính tả › Tự sửa: "Sửa cả từ trước theo cụm" và "Sửa gõ nhầm phím bên cạnh" (bật mặc định).

## Mới ở v6.2

- **Trả từ tiếng Anh đúng hơn (Telex)** — từ có sẵn chữ đúp trùng phím dấu như `traffic`, `necessary`, `address` không còn ra "trafic", "nêcsary", "ađress".
- **Macro có khoá chứa phím dấu Telex bung được** — `omw`, `ddc`… như UniKey/OpenKey.
- **Nhớ Việt/Anh khi mở lại app**, và **thêm từ đang bôi đen vào từ điển cá nhân** qua menu chuột phải › Dịch vụ.
- Phím tắt chỉ-modifier (⇧⌥, chạm ⌃/⌥) không còn kích hoạt khi giữ phím lâu.

## Mới ở v6.1

- **Giữ từ ổn định hơn** — vkey huỷ thao tác chạm phím còn dở khi ngừng nhận phím hoặc tắt tính năng.
- **Nhập macro rõ ràng hơn** — giữ nguyên dòng đầu có `*** version=` trong cụm dài và báo số mục mới, trùng hoặc lỗi. Hãy xuất lại tệp VIQR ở dạng UTF-8 trước khi nhập.
- **Đường gõ Telex và VNI gọn hơn** — giảm xử lý lặp. Bộ mẫu gõ vẫn khớp v6.0.

## Mới ở v6.0

- **Gõ tắt kiểu UniKey cho Telex** (tắt mặc định) — `cc→ch`, `kk→kh`, `nn→ng`…; đầu từ `f→ph`, `j→gi`, `w→qu`; cuối từ `g→ng`, `h→nh`, `k→ch`.
- **Chạm ⌃ hoặc ⌥ giữa từ để giữ nguyên từ** (tắt mặc định) — xuống từ không kiểm chính tả, tự sửa, bung macro.
- **Macro dạng UniKey / OpenKey (.txt)** — nhập và xuất được.
- **Phím tắt (Shortcuts) + `vkey://`** — đổi Việt/Anh, đặt Telex/VNI, mở Cài đặt. Xem [cách thêm tác vụ trên macOS](#dùng-vkey-trong-phím-tắt).

## Mới ở v5.3

- **⌫ ngay sau khi tự sửa = hoàn tác** — trả lại đúng chữ đã gõ; chữ đó vào danh sách "Chữ không tự sửa" (tab Chính tả) nên không bị sửa lại. Tab Thống kê có nhật ký "Đã tự sửa tuần này" với nút "Không sửa nữa".
- **Học cụm từ có nghĩa bạn hay dùng** — đếm âm tiết và cụm 2–3 âm tiết có trong từ điển qua nhiều tuần, giúp tự sửa chọn đúng từ (◆ = từ ghép); chỉ lưu trên máy, không đụng từ điển cá nhân.
- **Cài đặt gọn hơn** — mọi công tắc tự sửa về mục "Tự sửa" ở tab Chính tả; bỏ "Gợi ý sửa lỗi" và nhóm "Nâng cao" một công tắc; công tắc thống kê lên đầu tab Thống kê. Lựa chọn cũ được giữ.
- Vá: không còn chờ nạp từ điển khi vừa mở app; gợi ý cùng điểm không còn tự thay bừa.

## Mới ở v5.2

- **Gõ thừa phím không còn ra chữ lặp vô nghĩa** — `khoongg` → "không", `thhanhf` → "thành", `chuwaaa` → "chưa", `sinhh` → "sinh"; VNI `khong6g` → "không". Chỉ tự thay khi chắc chắn, giữ hoa/thường; từ tiếng Anh, tên riêng viết hoa, camelCase giữ nguyên.
- **Hiểu ngữ cảnh cụm 2–3 từ** — từ vừa gõ trước giúp chọn đúng giữa các ứng viên gần nhau (`nhà cuwwar` → "nhà cửa").
- **Từ điển tự sửa riêng** — tần suất ~8.900 âm tiết + ~57.900 từ ghép 2–3 âm tiết; tần suất từ bạn hay gõ chỉ giúp xếp hạng, không đụng từ điển cá nhân. Tắt bằng "Tự sửa lỗi gõ nhầm" hoặc "Tự sửa khi tin cậy cao".

## Mới ở v5.1

- **⌫ ra đúng chữ khi gõ lại** — Telex `seenh` rồi ⌫ nay ra "sên" thay vì "seen" (12 âm tiết `sê…` như *sênh*, *sến*, *sếp*). Xoá lùi dựng lại từ bằng chính đường gõ tới, nên ⌫ luôn cho cùng kết quả với gõ lại các phím còn lại.

## Mới ở v5.0

**Chặn chữ không có nghĩa, dấu tự do mặc định và giao diện mới.**

- **Cài đặt "Từ lạ" (tab Chính tả)** — chữ có dấu mà không phải âm tiết tiếng Việt thật (vd *thoàng*) được xử lý theo 4 chế độ: **Trả phím thô** (mặc định), **Chặn khi gõ**, **Tự sửa** (khi chỉ có một ứng viên), **Chỉ báo** (HUD gợi ý). Không áp cho từ điển cá nhân, tên riêng bạn tự viết hoa, chữ không nguyên âm (*đc*). ⚠️ Ai hay gõ tên riêng bằng chữ thường: thêm vào từ điển cá nhân hoặc chọn "Chỉ báo".
- **Dấu tự do mặc định** — gõ mũ sau phụ âm cuối đã chạy (`benhe` → "bênh", `khuanag` → "khuâng"). Công tắc "Đặt dấu tự do" đổi tên thành **"Cho phép âm tiết ngoài từ điển"**; lựa chọn cũ giữ nguyên.
- **Giao diện mới** — công tắc rõ bật/tắt, tiêu đề mục dễ đọc, tab Chung sắp lại theo thứ tự hay dùng, tab Thống kê tách thẻ *Sao lưu & riêng tư*, menu bar gọn hơn, VoiceOver đọc được mọi nút biểu tượng.
- **Lõi gõ gọn hơn**, kiểm bằng ảnh chụp vàng 7.184 âm tiết; 496 test, 0 cảnh báo biên dịch.

## Mới ở v4.37

**Bản tái cấu trúc & tối ưu nội bộ — gọn mã nguồn, sửa lỗi phông chữ giao diện và tối ưu ổn định. Hành vi gõ tiếng Việt giữ nguyên.**

- **Phông chữ tuỳ chọn hoạt động đồng bộ** ở cả cửa sổ Cài đặt lẫn Menu bar; sửa cỡ chữ bị to nhầm ở mục "Khởi động cùng máy tính" trong màn hình Onboarding.
- **Tab Thống kê & Sao lưu mượt hơn** — cache cụm từ hay gõ thay vì tính lại mỗi lần vẽ giao diện; cửa sổ nâng cấp không còn mở trùng.
- **Ổn định hơn ở tầng lõi & Accessibility** — loại bỏ mutable state trong `Engine/` (thuần Foundation 100%), khoá đồng bộ timeout Accessibility và cắt retain cycle `EventHook`.
- **Tổ chức lại toàn bộ kiến trúc & bộ kiểm thử** — tách gọn các khối lớn, hợp nhất Design System / HUD / Sheet, bỏ 7.184 dòng từ điển trùng lặp trong mã nguồn; 448/448 test pass, 0 cảnh báo biên dịch.

## Mới ở v4.36

**Dành cho ai điều khiển một máy Mac khác qua Screen Sharing mà cả hai máy đều cài vkey. Nên cập nhật ở cả hai máy.**

- **Phím tắt ⇧⌥ chỉ đổi chế độ ở máy được điều khiển** — trước đây nó đổi luôn cả máy đang ngồi, nên lá cờ bên này lật vô cớ và rời cửa sổ điều khiển thì chế độ đã bị đổi ngoài ý muốn.
- **Biểu tượng menu bar thành hình màn hình khi vkey đứng ngoài** — lúc đó chế độ V/E là của máy kia; nhìn lá cờ trong cửa sổ điều khiển.
- **Chữ hoa gõ từ xa không còn thành chữ thường** sau khi vkey ở máy được điều khiển bị macOS ngắt một nhịp.
- **Gõ từ xa nhẹ hơn** — vkey ở máy đang ngồi không còn hỏi Accessibility ở mỗi phím cho cửa sổ điều khiển.

## Mới ở v4.35

**Bản gọn lại — đọc trước khi cập nhật nếu bạn đang dùng Lịch sử Clipboard, Đoán từ, Quy tắc theo tiêu đề cửa sổ hoặc Text Tools: bốn tính năng này đã được gỡ.**

- **Không còn mất tiếng Việt khi không ở ô mật khẩu** — vkey chỉ đứng ngoài (🔒) khi con trỏ đúng là ở ô mật khẩu. Trước đây một app giữ kẹt Secure Input (Chrome hay bị) làm mọi ô nhập trong app đó mất dấu. Khi Secure Input bật ngoài ý muốn, biểu tượng thành ⚠️ và menu nêu tên app đang giữ.
- **Tự đứng ngoài trong app điều khiển máy từ xa** — Screen Sharing, iPhone Mirroring, AnyDesk, RustDesk, TeamViewer, Windows App: phím đi thẳng để bộ gõ ở máy kia làm việc, hết cảnh hai bộ gõ cùng sửa một chuỗi phím. Muốn gõ dấu từ máy này thì đặt app đó là Tiếng Việt trong Smart Switch.
- **Chọn cách gửi phím theo từng app** — Nhanh / Có nhịp nghỉ / Từng phím, ở tab Smart Switch, để tự chữa một app rớt hoặc lặp chữ.
- **Gỡ bốn tính năng không phải việc của bộ gõ** — Lịch sử Clipboard, Đoán từ, Quy tắc theo tiêu đề cửa sổ, Text Tools; Smart Switch "Tự học" chỉ còn đề xuất chứ không tự ghi. Mã nguồn bớt khoảng 3.800 dòng.
- **Hướng dẫn cấp quyền đúng cho macOS 27** — mục này nay tên "Device Control and Data Access".

## Mới ở v4.34

**Bản sửa lỗi gõ — nên cập nhật nếu hay điều khiển máy qua Screen Sharing, dùng Smart Switch, hoặc từng thấy vkey "đang bật mà không ra dấu".**

- **Gõ được tiếng Việt khi điều khiển máy qua Screen Sharing** — trước đây phím từ máy khác bị bỏ hết nên không ra dấu, và ổ khoá trên menu bar kẹt mãi sau khi ô mật khẩu đã đóng.
- **Smart Switch giữ đúng chế độ** — không còn rơi về chế độ cũ khi gõ tên file trong hộp thoại Lưu, và đổi Việt/Anh bằng phím tắt không còn bị hoàn tác ngay ở phím kế tiếp (giữ tới khi đổi app).
- **Hết xoá nhầm chữ sau khi macOS tạm ngắt vkey** — máy tải nặng làm hệ thống tắt event tap một nhịp; nay bật lại là bắt đầu từ mới thay vì sửa tiếp trên từ đã lệch. Tab khi còn gợi ý cũng không còn làm hỏng chữ ở ô kế tiếp.
- **Menu nêu tên app đang giữ Secure Input** — một ô mật khẩu bỏ quên ở cửa sổ khác (thường là trình duyệt) có thể làm bộ gõ không nhận được phím; menu vkey nay nói rõ app nào và cách gỡ.

## Mới ở v4.33

**Bản sửa lỗi gõ — CẦN cập nhật nếu đang dùng v4.32: bản đó không gõ được tiếng Việt.**

- **Gõ lại được tiếng Việt, hết mất chữ** — v4.32 gửi chữ bằng một mã phím không hợp lệ nên app bỏ luôn cả event, trong khi lệnh xoá vẫn chạy: dấu không ra, chữ mất ở giữa/cuối, có lúc mất cả cụm — ở mọi app, kể cả TextEdit, Word, Claude Desktop và terminal.
- **Shift+mũi tên chọn chữ lại được, Shift+Enter không còn thành Enter** — v4.32 gỡ cờ Shift khỏi mọi phím trả về app, nên khi vkey nhận nhầm là "Shift kẹt" thì mũi tên chỉ dời con trỏ và app chat gửi tin đang viết dở. Nay chỉ gỡ cho phím chữ và Backspace.
- **Công cụ đo trong `Tools/probe` đo đúng chỗ** — robot gõ trước đây gửi phím vào điểm vkey không nhìn thấy, nên không phép đo nào bắt được hai lỗi trên.

## Mới ở v4.32

**Bản sửa lỗi gõ, nên cập nhật nếu chữ cái thứ hai ở đầu câu bị viết hoa, hoặc từ tiếng Anh bị xoá sai / thừa chữ.**

- **Chỉ chữ đầu câu được viết hoa** — chữ thứ hai không còn bị viết hoa theo ("Việt" không thành "VIệt"), và Backspace hết bị kẹt Shift nên xoá được.
- **Backspace trên từ tiếng Anh xoá đúng một ký tự** — "text" về "tex", "pass" về "pas", không bị đổi lại thành chữ có dấu.
- ~~Hết chữ thừa khi gõ từ tiếng Anh~~ — **đã gỡ ở v4.33**: cách sửa đó dùng một mã phím không hợp lệ, làm app bỏ mất chữ. Đo lại cho thấy mã phím cũ không hề chèn thêm chữ nào.

## Mới ở v4.31

**Bản sửa lỗi gõ, nên cập nhật nếu hay gõ tên riêng/thuật ngữ tiếng Anh hoặc gõ vào thanh địa chỉ Chrome.**

- **Space không còn gõ lại phím huỷ dấu** — gõ "photo" thấy "phôt", bấm thêm `o` để về "photo" thì Space giữ đúng "photonicat", không ra "photoonicat". Đúng cho mọi kiểu huỷ bằng gõ đúp `aa`/`oo`/`ee`/`ww`/`dd`; thử trên 239 nghìn từ tiếng Anh: 8.633 từ trước đây ra sai, nay ra đúng hết.
- **Thanh địa chỉ Chrome không còn tự nhận gợi ý trang** — trước đây gõ "photonicat" khi Chrome đang gợi ý photonicat.com ra "phototonicaticat.com". Nay gợi ý vẫn bôi đen như khi gõ bình thường; Backspace chỉ xoá phần gợi ý, không xoá nhầm chữ đã gõ.

## Mới ở v4.30

**Bản sửa lỗi bộ nhớ, nên cập nhật — áp dụng cho mọi người gõ tiếng Việt.** Mỗi lần vkey thay chữ (bỏ dấu, đổi nguyên âm) để lại 16 KB bộ nhớ không bao giờ trả lại; đây mới là phần chính của mức ~551 MB ở v4.28.

- **Mọi lần gửi phím dùng chung một nguồn phím** — trước đây mỗi lần thay chữ tạo một nguồn mới, macOS giữ lại 16 KB cho mỗi nguồn tới khi thoát app. Đo trên máy thật: 20 lần thay chữ → +20 vùng bộ nhớ ở 4.29, bản mới đứng yên.
- **Đính chính 4.29** — 435 MB đo trên v4.28 đến từ lỗi này chứ không phải từ HUD; 4.29 chỉ chặn phần nhỏ hơn của HUD.

## Mới ở v4.29

**Bản sửa lỗi bộ nhớ, nên cập nhật nếu bật Đoán từ.** Mỗi lần hiện gợi ý, v4.28 dựng mới cả khung HUD; AppKit giữ lại dữ liệu theo dõi của khung cũ.

- **HUD đoán từ dùng lại một khung duy nhất** — hết rò dữ liệu KVO của AppKit theo số lần hiện gợi ý (phần lớn hơn của mức 435 MB là lỗi khác, sửa ở v4.30).
- **Lịch sử clipboard gọn hơn** — không giữ bản ảnh/PDF mà Excel/Word/Safari kèm theo đoạn chữ; dán lại vẫn giữ định dạng.
- **Đường gõ phím nhẹ hơn** — không giải mã lại cài đặt (Smart Switch, macro, từ điển cá nhân, theme) ở mỗi phím.

## Mới ở v4.28

**Bản sửa lỗi tầng gửi phím, nên cập nhật nếu gõ Messenger qua app Plume (ô chat bong bóng).** 4.26/4.27 đã có NFC + cushion nhưng bị ghi đè app đích mỗi phím.

- **Hết mất chữ ở Plume kiểu "về"→"ề", "dở"→"ở", "fix"→"fx"** — panel nonactivating làm vkey tưởng đang gõ ở app nền. Nay nhận đúng app theo ô đang focus trước khi gửi phím.
- **WKWebView / Messenger** — tiến trình WebKit quy về app host; Messenger Electron giữ cushion như Plume.

## Mới ở v4.27

**Bản sửa lỗi tầng gửi phím, nên cập nhật nếu gõ Messenger qua app Plume.** Whitelist NFC ở 4.26 đã hết "chứ"→"cứ"; bản này vá lớp gửi còn lại.

- **Hết mất "đ" khi gõ "để" ở Plume** — Lexical trong WKWebView gộp backspace liên tiếp khi gửi `.batch`. Nay Plume dùng `.stepByStep` và giữ cushion ở transform 1 ký tự (miễn trừ hẹp, không đụng Telegram/Spotlight).
- **Rà lớp thanh trên nguyên âm đã có mũ/móc** — cùng số học NFD thừa 1 BS đã vá bằng NFC ở 4.26 (`để`, `về`, `điều`, `tiếng`, …).

## Mới ở v4.26

**Bản sửa lỗi tầng gửi phím, nên cập nhật nếu gõ Messenger qua app Plume (ô chat bong bóng).** Một thay đổi nhỏ; cách gõ ở app khác không đổi.

- **Hết mất chữ ở Plume** — gõ "chứ" trước đây thành "cứ" (mất phụ âm) vì vkey đếm backspace theo NFD trong khi WKWebView xoá theo grapheme. Nay dùng NFC như Safari / Telegram.

## Mới ở v4.25

**Bản sửa lỗi tầng gửi phím, nên cập nhật nếu gõ trong Zalo/Messenger/Slack hoặc app Electron.** Hai thay đổi ở đường nóng; cách gõ khi ô ổn định không đổi.

- **Giữ trục gõ suốt một từ trong web content Electron** — khi Accessibility hiccup đổi phân loại ô giữa chừng, vkey không còn lật sang đếm backspace sai rồi ăn ngược vào chữ đã gõ. Chỉ chốt nhánh NFD sau lần gửi đầu có backspace thật; hộp thoại Lưu AppKit vẫn tự hội tụ khi AX báo sai.
- **Hết race timeout Accessibility** giữa mỗi phím và refresh nền — giảm hiccup `kAXRole` làm lật trục giữa từ.

## Mới ở v4.24

**Bản sửa lỗi gõ, nên cập nhật.** 23 lỗi trong cách bỏ dấu và cách gõ lại chữ, tìm bằng một đợt rà soát toàn bộ engine rồi kiểm chứng lại trên cả 7.184 âm tiết tiếng Việt.

- **VNI gõ được vần "ươ" theo đúng trình tự chuẩn** — trước đây `nu7o7c1` ra "nuóc" chứ không phải "nước", vì phím `7` thứ hai lại tắt dấu móc thay vì giữ. Ảnh hưởng **235 âm tiết**, gồm những từ thông dụng nhất: *được, người, trường, nước, hương, thương*. Chỉ lối gõ tắt một phím `7` mới đúng, nên lỗi này ẩn suốt nhiều bản.
- **Gõ dấu thanh trước dấu mũ giờ chạy** — `tifeen` ra "tiền", `vijeec` ra "việc", `xusaat` ra "xuất". Thêm **557 âm tiết** gõ được theo lối tự do này.
- **Bốn nhóm vần bị chặn oan nay gõ được** — *xẻng, kẻng* và cả họ vần "eng", cùng *khuâng*, *yểng*, *ngoéo, khoèo, ngoẹo, ngoáo*.
- **Xoá lùi sau khi đã xuống từ không còn nuốt dấu** — gõ "chào", Space, rồi Backspace hai lần: trước ra "cha", nay ra "chà". Với "đường" thì trước mất sạch cả đ, ư, ơ lẫn dấu huyền.
- **Huỷ dấu bằng cách gõ đúp phím dấu giờ luôn có tác dụng** — trước đây với chữ mà bộ gõ tự đoán dấu (`thfi` → "thì") thì gõ `f` bao nhiêu lần dấu vẫn không mất.
- **"Đặt dấu tự do" không còn phá chữ tiếng Anh** — bật tính năng này rồi gõ *art* trước đây ra "ảt", *text* ra "tẽt". Đo trên 63 từ mẫu: 28 từ hỏng, nay 0.
- **Gõ được tên riêng bắt đầu bằng "Kr"** — *Krông Pắc, Krông Ana, Krông Bông*.
- **Gõ tắt (macro) sửa hai lỗi** — `PM` không còn tự biến thành `±`, và gõ tắt giờ bung được ở **đầu câu** (trước đây `vn` ở đầu dòng không ra "Việt Nam" vì đã bị viết hoa thành `Vn`).
- **Phím Enter ở bàn phím số** giờ được nhận là kết thúc từ, không còn làm hỏng chữ ở dòng trước.

Lịch sử đầy đủ các phiên bản trước: [CHANGELOG.md](CHANGELOG.md)

## Hình ảnh

<p align="center">
  <img src="images/menubar-menu.png?v=60000" width="200" alt="Menu bar">
  <img src="images/hud-toggle-vi.png?v=50000" width="300" alt="HUD VI/EN">
  <img src="images/hud-notice.png?v=50000" width="300" alt="HUD Từ lạ">
</p>

<p align="center">
  <img src="images/general-settings.png?v=60100" width="200" alt="Tab Chung">
  <img src="images/general-settings-light.png?v=60100" width="200" alt="Tab Chung (sáng)">
  <img src="images/smart-switch-settings.png?v=50000" width="200" alt="Tab Smart Switch">
  <img src="images/macro-settings.png?v=60000" width="200" alt="Tab Macro">
  <img src="images/spellcheck-settings.png?v=60000" width="200" alt="Tab Chính tả">
  <img src="images/statistics-settings.png?v=60000" width="200" alt="Tab Thống kê">
  <img src="images/theme-settings.png?v=50000" width="200" alt="Tab Giao diện">
</p>

## Tính năng chính

| Nhóm | Điểm nổi bật |
|------|----------------|
| **Gõ** | Telex & VNI · gõ tắt kiểu UniKey cho Telex · kiểu đặt dấu mới/cũ (`oà` ↔ `òa`) · **đặt dấu ở vị trí bất kỳ** (mặc định, cả mũ sau phụ âm cuối: `benhe` → bênh) · cho phép âm tiết ngoài từ điển · tự động sửa lỗi gõ nhầm · viết hoa đầu câu · phụ âm vay mượn z/w/j/f · Unicode UTF-8 · keypad VNI & Caps Lock chuẩn macOS |
| **Song ngữ** | Space Restore · Esc hoàn tác về phím thô · gõ tiếng Anh ổn định trong mode VN · nhớ VI/EN theo từng app |
| **Smart Switch** | 3 trạng thái mỗi app: 🇻🇳 Tiếng Việt · 🇺🇸 Tiếng Anh · ⛔ Không sử dụng vkey · đề xuất từ Thống kê (bạn duyệt, vkey không tự ghi) · thêm nhanh từ danh sách app đang chạy · đổi V/E bằng phím tắt được giữ tới khi đổi app · chọn cách gửi phím theo từng app (Nhanh / Có nhịp nghỉ / Từng phím) |
| **Chính tả** | Kiểm tra chính tả lúc kết từ, **chính sách khôi phục** chọn được (vd Cân bằng) · **Từ lạ**: chữ có dấu không phải âm tiết thật → trả phím thô / chặn khi gõ / tự sửa / chỉ báo HUD · **tự sửa theo cụm từ & thói quen**: gõ thừa / lặp phím (`khoongg` → "không"), phụ âm đầu sai luật (`kais` → "cái"), quên phím dấu / gõ nhầm phím bên cạnh / thiếu một chữ / lỗi kép khi ghép đúng cụm với các từ trước (`hanhj phuc` → "hạnh phúc", `con nguowf` → "người", `mô tta` → "tả") hoặc tạo cặp âm tiết quen trên Wikipedia (`tôi khongg` → "không"); chữ viết tắt khi chat như `hqua` giữ nguyên, **sửa cả từ trước gõ hỏng khi từ sau làm rõ cụm** (`lmaf vieecj` → "làm việc"), **sửa chữ có thật lạc cụm theo thói quen** (`tương tuwju` → "tương tự"); **⌫ ngay sau để hoàn tác** (hồi tiếp âm vào thói quen; 2 lần ⌫ cùng chữ mới đưa vào "Chữ không tự sửa") · đồng nhất dấu cũ/mới (`hòa` ≡ `hoà`) · từ điển tham chiếu Anh–Việt · từ điển cá nhân (giữ tiếng Việt / khôi phục tiếng Anh; thêm từ đang bôi đen qua menu Dịch vụ) · cập nhật từ điển từ GitHub |
| **Từ điển** | Nhúng sẵn **7 184 âm tiết tiếng Việt + 10 949 từ tiếng Anh dự phòng offline** (lọc bằng SCOWL + Open English WordNet + `wordfreq`); sau khi nhận gói cập nhật v13 từ GitHub (app tự tải im lặng lúc khởi động, tối đa 1 lần/24h): **8 793 âm tiết + 10 948 từ tiếng Anh + 3 019 cặp Anh–Việt** · từ điển tự sửa nhúng: tần suất 8 799 âm tiết + 77 534 cụm 2–4 âm tiết + 451 705 cặp âm tiết kề nhau (undertheseanlp + Kaikki Wiktionary vi/en + `UD_Vietnamese-VTB` + collocation khai phá từ Wikipedia tiếng Việt đã lọc bài bot) |
| **Macro** | Viết tắt → cụm dài, nhập/xuất JSON và `.txt` UniKey/OpenKey · gợi ý macro từ cụm hay gõ |
| **Thống kê** | Top từ/cụm có nghĩa tuần (ghi đủ âm tiết không dấu & từ Anh thuần, cắt cụm theo ranh giới câu/Enter/app, ẩn cụm thuần hư từ) · **cụm từ có nghĩa bạn hay dùng** (phân đoạn mệnh đề DP qua nhiều tuần, đánh dấu từ ghép — giúp tự sửa chọn đúng từ) · **sổ lỗi gõ** qua nhiều tuần (chữ đã sửa, bỏ sót, hoàn tác; lỗi quen được sửa ngay) · top cụm tiếng Anh dùng nhiều · top app dùng nhiều · các tuần đã đóng · sao lưu/khôi phục JSON · quản lý & xóa cụm |
| **Giao diện** | Menu bar panel · Cài đặt sidebar 6 tab · 3 theme: **Mặc định** / **Liquid Glass** / **Neural AI** · màu nhấn · phông chữ · độ bo góc · mật độ dòng · Sáng / Tối / Hệ thống |
| **HUD** | Capsule VI/EN giữa màn hình, chỉnh được độ đậm |
| **Tiện ích** | Nhớ Việt/Anh khi mở lại app · lệnh trong Phím tắt của macOS và qua `vkey://` · tự động cập nhật im lặng qua Sparkle, dialog tiếng Việt · tự khởi động cùng hệ thống · tự tắt khi đổi sang bộ gõ khác · VietQR donate |
| **Tương thích** | Chrome omnibox (axDirect) · Electron/Office/terminal · QWERTZ/AZERTY/Dvorak · bypass ô password (secure input), báo tên app nền đang giữ secure input · gõ được qua Screen Sharing · tự đứng ngoài trong app điều khiển máy từ xa (Screen Sharing, AnyDesk, RustDesk, TeamViewer, Windows App…) |

Dữ liệu thống kê & từ điển cá nhân **chỉ lưu cục bộ** — không telemetry.

## Cài đặt

1. Tải `vkey-x.y.dmg` từ [Releases](../../releases/latest) → kéo vào `Applications`.
2. **System Settings → Privacy & Security → Accessibility** → bật `vkey`. Trên **macOS 27** mục này đổi tên thành **Device Control and Data Access** (Điều khiển thiết bị và truy cập dữ liệu); mục "Accessibility / Trợ năng" còn lại trong thanh bên là mục khác.
3. Tắt rồi mở lại app lần đầu.

> Từ v3.5 app được **ký Developer ID & notarized** — kéo ra `Applications` rồi mở bình thường, không cần chuột phải → Mở. Nâng cấp từ bản ≤3.4 có thể phải cấp lại quyền Trợ năng **một lần**.
>
> Từ **v4.18** chính file `.dmg` cũng được ký + notarize nên mở thẳng được. Với bản **≤ 4.17**, bước mở dmg có thể hiện cảnh báo "Apple could not verify…" — chuột phải → Open, hoặc System Settings → Privacy & Security → Open Anyway.

<details>
<summary>Build từ source</summary>

Yêu cầu macOS 14+, Xcode 15.3+.

```bash
git clone https://github.com/tuanlongsav/vkey.git
cd vkey
xcodebuild -project vkey.xcodeproj -scheme vkey \
  -configuration Release -derivedDataPath /tmp/vkey-release \
  CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO clean build
ditto /tmp/vkey-release/Build/Products/Release/vkey.app /Applications/vkey.app
```

</details>

## Sử dụng nhanh

### Menu bar

Click cờ 🇻🇳/🇺🇸 trên menu bar.

| Thao tác | Cách dùng |
|----------|-----------|
| Chuyển VI ↔ EN | Nhấn + nhả **⇧⌥** (mặc định) hoặc segmented **VI \| EN** trên panel |
| Kiểu gõ | Segmented **Telex \| VNI** trên một dòng |
| Bật/tắt nhanh | Công tắc Smart Switch · Macro |
| Cài đặt | **Cài đặt** (⌘,) |
| Đổi theme | **Giao diện** → Mặc định / Liquid Glass / Neural AI |
| Hàng cuối panel | ☕ Ủng hộ tác giả · ℹ️ Giới thiệu vkey · 🔄 **Kiểm tra cập nhật** (cập nhật thủ công) · số phiên bản |
| Thoát | **Thoát vkey** (⌘Q) |

**Icon menu bar:** 🇻🇳 gõ VN · 🇺🇸 gõ EN · 🖥 đang đứng ngoài trong app điều khiển máy từ xa (bộ gõ ở máy kia lo) · 🔒 đang ở ô password · ⚠️ Secure Input đang bật dù không ở ô password, vkey có thể không nhận được phím (vkey hiện thông báo nổi nêu tên app đang giữ; menu cũng ghi) · ⚙️ chưa cấp quyền

### Cài đặt — 6 tab

| Tab | Nội dung chính |
|-----|----------------|
| **Chung** | Bộ gõ (gõ tiếng Việt, Telex/VNI, kiểu đặt dấu `hoà · thuỷ` / `hòa · thủy`) · Khi gõ (viết hoa đầu câu, phụ âm z w j f, Cho phép âm tiết ngoài từ điển, chạm ⌃/⌥ để giữ nguyên từ; Telex: gõ tắt phụ âm đầu, phụ âm đầu/cuối nhanh) · Chuyển tiếng Việt / tiếng Anh (phím tắt ⇧⌥, thông báo khi chuyển + độ đậm, tạm dừng khi dùng bộ gõ khác) · Hệ thống (mở cùng macOS, tự động cập nhật, cho phép lệnh `vkey://`) |
| **Smart Switch** | Danh sách ứng dụng với 3 lựa chọn: 🇻🇳 Tiếng Việt · 🇺🇸 Tiếng Anh · Không sử dụng vkey · Tự học từ Thống kê (bảng đề xuất để duyệt; dòng do tự học ghi có nhãn riêng) · chọn nhanh từ ứng dụng đang chạy · Cách gửi phím theo ứng dụng |
| **Macro** | Bật/tắt Macro · viết tắt → cụm dài · danh sách macro · nhập/xuất `vkey-macros.json` và `.txt` UniKey/OpenKey · gợi ý từ thường gõ |
| **Chính tả** | Kiểm tra chính tả · Tự sửa (khi đang gõ `thfi` → thì; khi xuống từ `khoongg` → không, ⌫ để hoàn tác; sửa cả từ trước theo cụm; sửa gõ nhầm phím bên cạnh; sửa từ có thật theo thói quen; danh sách chữ không tự sửa) · Từ lạ (4 thẻ: Trả phím thô / Chặn khi gõ / Tự sửa / Chỉ báo; mờ khi bật "Cho phép âm tiết ngoài từ điển") · Khôi phục tiếng Anh + cách xử lý từ hợp cả hai (Ưu tiên Việt / Cân bằng / Ưu tiên Anh) + từ điển tham chiếu Anh–Việt · từ điển cá nhân + đề xuất hàng tuần + tính đề xuất từ thống kê |
| **Thống kê & Sao lưu** | Công tắc *Ghi nhận thống kê sử dụng* ở đầu tab. Thẻ *Thống kê*: ô số liệu tuần · từ tiếng Việt dùng nhiều · cụm từ có nghĩa bạn hay dùng (◆ = từ ghép) · từ / cụm ngoài tiếng Việt · sổ lỗi gõ (nút "Không sửa nữa") · ứng dụng dùng nhiều · các tuần trước. Thẻ *Sao lưu & riêng tư*: sao lưu/khôi phục JSON (kèm tự động hỏi sao lưu khi cập nhật app) · quyền riêng tư & chẩn đoán |
| **Giao diện** | Theme (Mặc định / Liquid Glass / Neural AI) · màu nhấn · phông chữ · độ bo góc · mật độ dòng menu · cường độ phát sáng (Neural AI) |

Nút **Sáng / Tối / Hệ thống** nằm trên thanh tiêu đề cửa sổ Cài đặt, không nằm trong tab.

### Phím đặc biệt khi gõ

| Phím | Tác dụng |
|------|----------|
| **Space** | Khôi phục từ tiếng Anh bị gõ nhầm (Space Restore); đã gõ đúp để huỷ dấu thì giữ nguyên chữ đang hiện |
| **Esc** | Hoàn tác về phím thô, reset buffer |
| **⌃ / ⌥ (chạm rồi thả)** | Nếu đã chọn trong tab Chung: giữ nguyên từ đang gõ khi xuống từ |
| **ss/ff/rr/xx/jj** | Giữ phím đúp cho từ tiếng Anh (`staff`, `off`…) |

### Dùng vkey trong Phím tắt

Trên macOS, tạo một phím tắt mới rồi tìm **vkey** trong thư viện tác vụ của trình soạn. Chọn **Đổi gõ tiếng Việt / tiếng Anh**, **Đặt kiểu gõ** hoặc **Mở Cài đặt vkey**. [Hướng dẫn thư viện tác vụ của Apple](https://support.apple.com/guide/shortcuts-mac/apdc33e4f4da/mac).

Nếu dùng tác vụ **Mở URL**, nhập `vkey://toggle`, `vkey://telex`, `vkey://vni` hoặc `vkey://settings` và bật **Cho phép lệnh vkey://** ở Cài đặt vkey › Chung › Hệ thống. Công tắc này chỉ kiểm soát liên kết `vkey://`.

## FAQ

**Có an toàn không?** Mã nguồn mở GPL v3. Không gửi dữ liệu đi đâu.

**Tại sao cần quyền Accessibility?** vkey bắt phím toàn hệ thống (CGEvent tap) để transform ký tự — giống OpenKey/EVKey. (macOS 27 gọi quyền này là *Device Control and Data Access*.)

**Khác UniKey/OpenKey?** Engine Swift độc lập (fork [Caffee](https://github.com/khanhicetea/Caffee)), không dùng code UniKey/EVKey. Chỉ Telex + VNI, triết lý tối giản.

**DMG có notarized không?** Có — app bên trong từ v3.5, và chính file DMG từ v4.18. Bản ≤ 4.17 mở DMG có thể gặp cảnh báo Gatekeeper một lần (xem mục [Cài đặt](#cài-đặt)).

## Nguồn gốc & giấy phép

Fork mở rộng từ **[Caffee](https://github.com/khanhicetea/Caffee)**; học hỏi thêm từ **[XKey](https://github.com/xmannv/xkey)** và **[GoNhanh.org](https://github.com/khaphanspace/gonhanh.org)**. Từ điển: [common-vietnamese-syllables](https://github.com/vietnameselanguage/syllable), [undertheseanlp/dictionary](https://github.com/undertheseanlp/dictionary), Wiktionary (Kaikki.org), [UD_Vietnamese-VTB](https://github.com/UniversalDependencies/UD_Vietnamese-VTB), [SCOWL](https://github.com/en-wl/wordlist), [Open English WordNet](https://github.com/globalwordnet/english-wordnet) và `wordfreq`; tần suất cụm từ, cụm hay đi với nhau và cặp âm tiết kề nhau đếm trên [Wikipedia tiếng Việt](https://vi.wikipedia.org/) (CC BY-SA 4.0, chỉ nhúng số đếm) — chi tiết [LICENSE-DATA.md](LICENSE-DATA.md).

**Giấy phép:** [GPL v3](LICENSE) (code) · CC BY-SA 4.0 (dữ liệu từ điển phái sinh).

Kiến trúc kỹ thuật: [app-arch.md](app-arch.md) · Release: [RELEASE.md](RELEASE.md)
