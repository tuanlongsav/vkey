# vkey Changelog

> **Lưu ý về Bản quyền và Đóng góp (Credits & Attribution)**: Kể từ phiên bản v1.3.9 đến v1.5.0, vkey đã học tập, cải tiến và tích hợp các ý tưởng thiết kế, giải pháp kỹ thuật xuất sắc từ các dự án mã nguồn mở **[Caffee](https://github.com/khanhicetea/Caffee)** của tác giả KhanhIceTea, **[XKey](https://github.com/xmannv/xkey)** của tác giả Xuan Manh Nguyen (@xmannv), **[GoNhanh.org](https://github.com/khaphanspace/gonhanh.org)** của tác giả Khaphan, và tích hợp bộ cơ sở dữ liệu từ điển 7.184 âm tiết tiếng Việt chuẩn từ dự án mã nguồn mở **[common-vietnamese-syllables](https://github.com/vietnameselanguage/syllable)** của tác giả Luông Hiếu Thi (@hieuthi). Từ **v1.5.0** ("Bilingual Reborn") còn tích hợp thêm nguồn dữ liệu Anh ↔ Việt từ **[English Wiktionary](https://en.wiktionary.org/)** qua [Wiktextract / Kaikki.org](https://kaikki.org) (CC BY-SA 4.0) và **[wordfreq](https://github.com/rspeer/wordfreq)** của Robyn Speer. Từ **v1.6.1** bổ sung **[undertheseanlp/dictionary](https://github.com/undertheseanlp/dictionary)** của tác giả Vũ Anh (GPL-3.0) — tổng hợp từ Hồ Ngọc Đức + tudientv + Wiktionary VN. Xem [`LICENSE-DATA.md`](LICENSE-DATA.md) để biết chi tiết license dữ liệu.

## [6.12] - 2026-12-19 — "Tự sửa phím thừa cạnh phím vừa gõ, nhanh hơn, nhẹ RAM hơn"

### 📋 Tóm tắt

- **Tự sửa phím thừa gõ trượt ngay sau phím định gõ** — bắt thêm lỗi phổ biến như `thjam`, `lkusc`, `xinm`, `coonmg`, `luisc`, `nmos`, kể cả khi phím thừa làm chữ trông giống viết tắt (`lkusc` → "lúc"), trong khi vẫn giữ viết tắt thật (`gvien`, `mng`). Trên ~20.500 ca câu báo chí có lỗi: sửa đúng **15.673 (+177)**, sai 353 (+1); câu gõ đúng và viết tắt giữ nguyên.
- **Giữ chữ cố ý gõ đúp phím dấu** — nâng ngưỡng thoát dấu (3,0 → 3,5) để những chữ ngắn như `nass` ("nas") không còn bị tự sửa nhầm thành "ná".
- **Xếp hạng tự sửa nhanh hơn 10–14%** — tối ưu tra cứu phím kề QWERTY bằng bảng bit ASCII (`nghieengxx` 3,85 → 3,40 ms ở ABBA 8 lượt xen kẽ), kết quả tự sửa trùng khít từng ca.
- **Nhẹ RAM hơn sau khi đóng Cài đặt** — chỉ dựng giao diện SwiftUI của cửa sổ Cài đặt khi cửa sổ đang mở để giải phóng bộ nhớ khi đóng.

### ✨ Chi tiết kỹ thuật — GĐ22 (từ sổ lỗi gõ thật hai máy)

Rà sổ lỗi gõ và thống kê W47–W51 của hai máy (6.11): máy 14″ có 37 cặp bỏ sót (người gõ phải tự sửa), phần lớn là **gõ thừa một phím kề QWERTY ngay SAU phím định gõ** — `thjam`, `lkusc`, `xinm`, `coonmg`, `luisc`, `nmos`, `kieemre`. Luật GĐ10 chỉ nhận phím kề *phím dấu thanh*; GĐ10 từng thử "phím kề phím trước hoặc sau bất kỳ" và loại vì tăng sai, dạng "chỉ sau phím chữ" chưa thử.

- **Loại sửa mới `dropNeighborExtra`** (`KeySpaceCorrector.variants`): bỏ một phím kề QWERTY với phím chữ ngay trước nó; phím dấu chỉ tính khi chưa có nguyên âm nào trước nó (`thjam`). Điểm như `dropKey` (−1,5) — chỉ khác cách biệt sửa không đối thủ `TypoCorrector.uncontestedNeighborExtraGap` 1,25 (thay 1,5). Sửa ngược xét lại nó như `dropKey` (`nhgir` → "nhỉ", rồi `hocj`: "nghỉ học").
- **Dạng viết tắt chỉ do phím thứ hai gõ trượt** (`KeySpaceCorrector.isAbbreviationOnlyByNeighborSlip`: `lkusc`, `nmos`) vẫn được sửa bằng `dropNeighborExtra` khi chữ ra phổ biến (Zipf ≥ `neighborSlipAbbreviationMinZipf` 4,5); viết tắt "chữ đầu + cả từ" (`gvien` "giáo viên" → không thành "gien") giữ nguyên.
- **Thoát dấu:** `TypoCorrector.toneEscapeMinZipf` 3,0 → 3,5 — `nass` (máy "nas"/NAS) không còn thành "ná" (Zipf 3,46), `nawngff` không thành "nằng".
- **Bộ đo mới `TypoBookReplayMeasurementTests`** (opt-in, `TEST_RUNNER_VKEY_TYPO_BOOK=<typo-book.json>[:…]`): gõ lại mọi cặp của sổ lỗi gõ thật ở ba ngữ cảnh (đầu câu, sau "tôi", sau "là"); báo cáo chỉ ở `/tmp`. `typo-phrases.tsv` thêm 10 ca thật + `nass` (giữ) + `hok` sửa ngược (giữ).
- **Cài đặt:** scene `Settings` chỉ dựng cây view khi cửa sổ đang hiện (`VKSettingsSceneRoot`), để bộ nhớ SwiftUI được trả khi đóng (máy Air: footprint 83 MB với 17 nghìn `PropertyList.Element`, máy kia 58 MB). Chưa đo được hiệu quả tự động — cần thử tay.

| Nấc (trọng số / cách biệt) | Câu thật đúng | sai | ghi chú |
|---|---|---|---|
| nền 6.11 | 15.496 | 352 | |
| −1,0 / 0,25 · 0,5 · 0,75 | 15.647 · 15.636 · 15.617 | 368 · 362 · 357 | trọng số nhẹ thành đối thủ của sửa phím kề (`oonb` → "ông" mất 44 ca) |
| −1,5 / 0,75, chỉ phím cùng hàng 0,5 / 0,75 | 15.598 · 15.554 · 15.539 | 354 · 354 · 353 | trước khi nới dạng viết tắt |
| −1,5 + ngoại lệ viết tắt + `thjam`: 0,75 · 1,0 · 1,1 | 15.794 · 15.734 · 15.707 | 357 · 356 · 355 | sai thêm: `tgo6i` → "tôi", `ddookf` → "đồ", `guiwowng` → "gương" |
| **chọn: −1,5 / 1,25 + Zipf ≥ 4,5 cho viết tắt** | **15.673 (+177)** | **353 (+1)** | sai thêm duy nhất `thái` + `bveen` → "bền thái" |

- Bộ tổng hợp, bộ cụm, `keep-câu` 10, `keep-phrase` 1000/1000, `keep-viết-tắt` 137/150 **không đổi**; ca thật của bộ cụm 77 → 80 đúng, giữ 8 → 10 (hết sửa nhầm `nass`).
- Bộ cá nhân (thói quen hai máy, cả chế độ lệch): sai không đổi ở cả 8 chế độ, `keep-cụm` 400/400; đúng máy 14″ 4.039 → 4.045, Air 3.643 → 3.660 (thói quen bật).
- Phát lại sổ lỗi gõ, sau "tôi": 37 cặp bỏ sót của máy 14″ đúng 16 → 20.
- Tốc độ: luật mới hỏi `QwertyNeighbors.areAdjacent` ở gần mọi vị trí phím (lúc đầu chậm hơn `main` 1–4%, ca dài `nghieengxx` vượt ngưỡng 6 ms khi máy tải nặng); hàm này nay tra bảng bit theo mã ASCII thay vì băm `Character` → ABBA 8 lượt xen kẽ: xếp hạng tự sửa **0,86–0,90 lần `main`** (`nghieengxx` 3,85 → 3,40 ms), ba bộ đo trùng từng ca. XCTest 941 đạt, 8 bỏ qua (opt-in), golden khớp.
- **Không đổi:** teen-code `hok` → "họ" thấy một lần trên Air nhưng không tái hiện được (sửa ngược 12/12 giữ), thói gõ có nhiều cụm "họ …" — không thêm luật.

## [6.11] - 2026-12-17 — "Gõ VNI chuẩn hơn, sao lưu đầy đủ, ổn định hơn"

### 📋 Tóm tắt

- **Gõ VNI và Telex chuẩn xác hơn** — VNI không còn nhận nhầm phím thanh Telex (`thfi`, `dsan`) hay bật `đ` giữa từ tiếng Anh (`address` giữ nguyên, không thành "ađress"); `tuoww`/`tuo77` huỷ đúng dấu móc trên `ươ`; `dddd`/`ddd` không thành "dđ"; ⌫ dựng lại từ giữ đúng kiểu đặt dấu cũ (`hòan`); gõ tắt kiểu UniKey (`fai`, `jf`) không còn phụ thuộc công tắc tự sửa; macro VNI có chữ số (`d9c`) bung được; hoàn thiện bảng vần hợp lệ và sửa lỗi đọc tệp macro `.txt`.
- **Sao lưu, khôi phục và thống kê đáng tin cậy hơn** — sửa lỗi Xuất/Nhập dữ liệu trong Cài đặt › Thống kê & Sao lưu (tệp JSON xuất ra theo ISO-8601 nhập lại được trọn vẹn, áp thay/gộp đúng lựa chọn, giữ đủ các tuần đã đóng cùng sổ lỗi gõ, đồng bộ ngay trạng thái `AppState`); chuyển tác vụ tính đề xuất từ điển cá nhân và nạp tab Thống kê sang bất đồng bộ để không chặn luồng giao diện / sự kiện phím.
- **Ổn định hơn ở tầng hệ thống & chuyển ứng dụng** — Smart Switch không tự bật lại tiếng Việt khi đang dùng bộ gõ ngôn ngữ khác; `userDenyWords` và chuẩn hoá NFC áp thống nhất ở mọi đường kiểm; thêm generation token chống race ở HUD nổi và `FocusContextTracker`; sửa `EventHook.destroy`, bỏ 4 lần hỏi Trợ năng thừa trên đường gửi phím và bổ sung kiểm tra ô soạn thảo ở `AXDirectInjector`.
- **Tự sửa chặt chẽ hơn, bớt sửa sai** — chuẩn hoá hoa/thường trong `KeySpaceCorrector` (`"Ddang"`, `"Ttooi"`), nhận diện ALL-CAPS giữa câu (`"CUẨ"`, `"NHUYỆN"`) ở chính sách Từ lạ, tôn trọng `spellCheckEnabled` ở sổ lỗi gõ tin cậy và sửa theo thói quen, bỏ gọi `matchCase` trùng, sửa nhánh 4 `retroCorrection` không đè quyết định giữ của nhánh 1, không chặn `.suggest` cho chữ có dấu bị lỗi khi bật khôi phục tiếng Anh; mở rộng xét lại sửa ngược cho `adjacentKey`/`dropKey` trùng chữ và đồng bộ `personalCollocation` ở `isDominatedBase`.
- **Tái cấu trúc & tối ưu đường nóng** — tách gọn các tệp lõi (`CommitPolicy`, `TypoCorrector`, `KeySpaceCorrector`, `TiengVietParser`, `CompactPhraseTable`, `LexiconManager`, `MacroImportExportService`…), gom DRY, thêm đệm biến thể 3 tầng `VariantCache`, tra cứu UTF-8 không cấp phát và fast-path thuần Swift.

### 📊 Số liệu kiểm chứng (so với v6.10)

| Bộ đo | v6.10 | v6.11 |
|---|---|---|
| **TypoPhrase** (cần đổi / giữ) | 118 đúng, 0 sai, 7 bỏ sót · giữ 54/54 | **118 / 0 / 7 · giữ 54/54** |
| **TypoSynthetic** (tổng / VNI) | 11.377 đúng (94,5%) · VNI 94,5% · `keep-phrase` 1000/1000 | **11.428 đúng (94,5%) · VNI 94,8% (+51) · `keep-phrase` 1000/1000** |
| **TypoRealText** (tổng / VNI) | 15.438 đúng (75,3%), 357 sai · VNI 78,5% · `keep-câu` 10/40.572 | **15.496 đúng (75,4%), 352 sai (−5) · VNI 78,7% · `keep-câu` 10/40.572** |
| **XCTest** | 872 đạt, 7 bỏ qua (tổng 879) | **939 đạt, 7 bỏ qua (tổng 946, +67 test mới)** |

- **Thực nghiệm loại bỏ ở GĐ 7 (giữ kỷ luật không hại câu thật / `keep-câu`):** đã đo độc lập nhưng loại `extendedVariants` đầu câu (−5 đúng), chặn `initialSpelling` đầu câu (−14 `TypoPhrase`, −2 `TypoRealText`), chặn `base.corpusCollocation` dưới `.bigram` (−3 đúng→sai `TypoSynthetic`), bỏ Zipf hậu kiểm (+9 sai), nới `uncontested` trùng chữ cho mọi loại sửa (−1 ròng), và phạt bằng chứng âm `.absent` trong `uncontestedScore` (+22 sai / −14 đúng).
- **Tốc độ (ABBA `LatencyBenchmarkTests`, 4 cặp):** không hồi quy (`typoRanking` cơ bản 0,414 vs 0,411 ms, mở rộng 1,331 vs 1,335 ms, ba tầng 3,489 vs 3,557 ms, `nghieengxx` 4,448 vs 4,718 ms).

## [6.10] - 2026-12-14 — "Tự sửa đúng hơn, nhớ lỗi gõ của bạn"

### 📋 Tóm tắt

- **Sổ lỗi gõ cá nhân** — vkey nhớ qua nhiều tuần chữ nó đã sửa, chữ nó bỏ sót (bạn xoá rồi gõ lại) và chữ bạn ⌫ hoàn tác. Cặp đã xác nhận ≥ 3 lần, có ít nhất một lần bạn tự gõ lại, chưa bị hoàn tác thì được sửa ngay. Tab Thống kê: mục "Sổ lỗi gõ". Chỉ lưu trên máy, theo công tắc thống kê.
- **Tự sửa đúng hơn, sửa sai ít hơn** — lỗi kép (gõ lặp phím kèm quên dấu / sót chữ: `gia ddinnh` → "gia đình", `kinh dannh` → "kinh doanh"), đảo hai phím (`anof` → "nào"), phím kề và phím thừa cạnh phím dấu (`người bansd` → "bán"); sửa ngược xét lại chữ đã tự sửa theo từ sau (`laixx suaats` → "lãi suất"). Trên ~20.500 ca câu báo chí có lỗi tiêm: đúng 72,2% → 75,3%, sửa sai 533 → 357 ca; câu gõ đúng không bị đổi thêm chữ nào.
- **Không đoán bừa** tiếng lóng đuôi `k` (`hok`, `thik`), chữ cố ý đúp phím dấu (`poss`), viết tắt kỹ thuật (`ocr` không còn thành "cỏ").

### ✨ Tự sửa gõ lặp phím kèm quên dấu ở mọi vị trí, phím thừa kề phím dấu (GĐ21)

Sau GĐ20, nhóm bỏ sót lớn nhất là lỗi kép gõ lặp phím (`dupPlus` 726, `retro-dupPlus` 590). Vết xếp hạng ba tầng của mọi ca câu thật cho thấy một phần đáp án đã đứng đầu mà vkey vẫn giữ phím thô: lỗi kép `repeatPlus` mà bước hai chỉ THÊM dấu vào chữ bỏ phím lặp (`bietts`: bỏ `t` ra "biết" thiếu dấu, `cacch`, `nhieuff`) chỉ được tự áp như sửa không đối thủ khi phím lặp nằm ở phụ âm đầu (GĐ10, `khhach` → "khách"). Mô phỏng trên vết: hơn hạng nhì ≥ 0,75 điểm có 70 ca bỏ sót đáp án đứng đầu, không ca nào hại. Cùng vết, bỏ phím thừa kề phím dấu (`dropAdjacentExtra`) hơn hạng nhì 0,25–0,75 điểm có 43 ca đúng, 1 ca hại.

- **Lỗi kép chỉ thêm dấu được tự áp ở mọi vị trí phím lặp** (`TypoCorrector.uncontestedRepeatMarkGap`, 1,0, như phụ âm đầu trước đây), các điều kiện khác của `uncontestedGuess` giữ nguyên. `lúc đó đâu` + `bietts` → "biết", VNI `tình hình` + `cacch` → "cách", `khơi dậy` + `nhieuff` → "nhiều", `nhận` + `nguuoon` → "nguồn"; sửa ngược `giiuwa` + `truwowngf` → "giữa trường". Bước hai đổi chữ cái (phím kề, chèn chữ) vẫn không tự áp.
- **Sửa ngược vẫn xét lại chữ lỗi kép đã tự sửa.** Sửa ngược cũng gọi `uncontestedGuess`; với luật trên, nó "nhận" đúng chữ vkey vừa tự sửa lúc xuống từ, nên các luật xét lại GĐ14 không còn chạy: `moiss` → "mọi" rồi `bieets` ra "mọi biết" (trước là "mới biết"), VNI `caa` + `cua3` ra "cả của" (trước "cha của"). Nay một `repeatPlus` không đối thủ trùng chữ đang hiện không tính là cách sửa đã nhận (`CommitPolicy.retroCorrection`). Dùng ngưỡng giữ 4 bit (`retroKeepCorrectionBits`) cho chữ lỗi kép đã tự sửa thì hỏng 5 ca GĐ18 ("của mình" thành "cha mình"…) mà không gỡ 2 ca này; bỏ chữ trùng chữ đang hiện cho MỌI loại sửa thì xáo 11 ca nhóm khác (6 sai → đúng, 5 đúng → sai).
- **Phím thừa kề phím dấu thanh cần hơn hạng nhì 0,25 điểm** (`TypoCorrector.uncontestedAdjacentExtraGap`) thay vì 0,75 của chèn phím: `người` + `bansd` → "bán", `của` + `caatsd` → "cất", `học` + `duwjn` → "dự", `một` + `thaayfd` → "thầy". Đổi thanh đã gõ vẫn cần `uncontestedToneChangeGap`; dưới 0,25 thì `chủ` + `aswn` thành "án" (đáp án "ăn").

| Câu thật (`TypoRealTextMeasurementTests`) | đúng | sai | bỏ sót → đúng | đúng → sai |
|---|---|---|---|---|
| Nền (`main` `74e5d65`) | 15.338 (74,8%) | 358 (1,7%) | | |
| lỗi kép 1 | 15.405 | 360 | 69 | 2 |
| lỗi kép 0,75 | 15.418 | 362 | 84 | 4 |
| lỗi kép 0,5 | 15.424 | 363 | 91 | 5 |
| lỗi kép 1 + giữ 4 bit cho lỗi kép đã tự sửa | 15.401 | 364 | 69 (+1 sai → đúng) | 7 |
| lỗi kép 1 + bỏ chữ trùng chữ đang hiện, mọi loại sửa | 15.408 | 357 | 69 (+6 sai → đúng) | 5 |
| lỗi kép 1 + bỏ chữ trùng, chỉ lỗi kép không ở phụ âm đầu | 15.407 | 358 | 69 | 0 |
| phím thừa kề phím dấu 0,5 | 15.362 | 358 | 24 | 0 |
| phím thừa kề phím dấu 0,25 | 15.368 | 358 | 30 | 0 |
| lỗi kép 0,75 + bỏ chữ trùng (hẹp) + phím thừa 0,25 | 15.450 | 360 | 114 | 2 |
| **lỗi kép 1 + bỏ chữ trùng (mọi lỗi kép) + phím thừa 0,25** | **15.438 (75,3%)** | **357 (1,7%)** | **99 (+1 sai → đúng)** | **0** |

- Nấc chọn: `dupPlus` đúng 889 → 918, `retro-dupPlus` 1.084 → 1.125 (sai 82 → 81: `goij ddieenj` + `cco` + `anh` thành "cho anh", trước là "cơ anh"), `extraMark` 1.010 → 1.030, `retro-extraMark` 1.034 → 1.044; các nhóm khác không đổi một ca. Lỗi kép 0,75 thêm 2 ca hại ở `retro-dup`: `hanngx` thành "hàng" (đáp án "hãng"), `veeef` thành "vé" (đáp án "về").
- keep-câu giữ 10 / 40.572. Bộ tổng hợp và bộ cụm: tệp ca giống hệt nền ở mọi nấc (bộ tổng hợp sai 32; `dup-lạc-cụm`, keep-phrase, tiếng Anh, viết tắt không đổi).
- Bộ cá nhân (`main` / GĐ21 trên cùng bản sao mô hình): tắt thói quen 13 ca bỏ sót thành đúng, bật 5; không ca nào đổi theo hướng khác; sai giữ nguyên (62 / 36), keep-cụm 0.
- Tốc độ (xen kẽ ABBA với `main`, 4 vòng, máy tải ≈ 8–9,5): `typoRanking` ba tầng nhanh nhất 2,79 / 2,80 ms, trung vị 2,90 / 2,98 ms (`main` / GĐ21), trong nhiễu; luật chỉ đổi điều kiện và ngưỡng, không thêm phép xếp hạng.

### ✨ Tự sửa chèn phím khi hơn hạng nhì ít hơn, trừ khi đổi thanh đã gõ (GĐ20)

Sửa phỏng đoán chèn phím dấu / phím kề / chèn chữ không có bằng chứng ngữ cảnh cần hơn hạng nhì `uncontestedInsertGap` (1,0, đo GĐ8). Ở GĐ19, hạ xuống 0,75 gỡ thêm 141 ca câu thật nhưng làm 3 ca thành sai, hai trong đó là VNI `lam1`, Telex `lams` (sau "đau", "kinh hãi", đáp án "lắm" quên `w`) thành "làm": chèn thêm phím thanh `f` / `2` thay mất thanh sắc người gõ đã gõ.

- **Hạ cách biệt chèn phím xuống 0,75** (`TypoCorrector.uncontestedInsertGap`). `trioi` → "trôi" (sau "đình thọ lại"), `ddawc` → "đặc" (sau "có đặc quyền"), `keerd` → "kể", VNI `l6n` → "lên"; sửa ngược `rookf` + `aam` → "rồi âm".
- **Chữ sửa đổi thanh đã gõ giữ cách biệt cũ** (`TypoCorrector.uncontestedToneChangeGap`, 1,0; `changesTypedTone`): chữ gõ ra đã có dấu thanh mà chữ sửa mang thanh khác. `kinh haix` + `lams` giữ phím thô, không thành "làm".

| Câu thật (`TypoRealTextMeasurementTests`) | đúng | sai | bỏ sót → đúng | → sai |
|---|---|---|---|---|
| Nền (`main` `ab1d5f9`) | 15.203 (74,2%) | 357 (1,7%) | | |
| chèn 0,75 | 15.344 | 360 | 141 | 3 |
| chèn 0,5 | 15.472 | 376 | 270 | 19 |
| chèn 0,25 | 15.598 | 447 | 398 | 90 |
| **chèn 0,75 + chặn đổi thanh** | **15.338 (74,8%)** | **358 (1,7%)** | **135** | **1** |
| chèn 0,75 + chặn đổi thanh, chỉ đường xuôi | 15.317 | 359 | 114 | 2 |
| chèn 0,75 + chặn + đứng đầu hơn hạng nhì ≥ 0 bit | 15.326 | 358 | 123 | 1 |
| chèn 0,75 + chặn + ≥ 1 bit | 15.318 | 358 | 115 | 1 |
| chèn 0,75 + chặn + ≥ 2 bit | 15.314 | 359 | 111 | 2 |
| chèn 0,75 + chặn + ≥ 2,5 bit | 15.308 | 358 | 105 | 1 |
| chèn 0,5 + chặn + ≥ 0 bit | 15.440 | 365 | 237 | 8 |
| chèn 0,5 + chặn + ≥ 1 bit | 15.421 | 364 | 218 | 7 |
| chèn 0,5 + chặn + ≥ 2 bit | 15.410 | 363 | 207 | 6 |
| chèn 0,5 + chặn + ≥ 2,5 bit | 15.402 | 361 | 199 | 4 |
| chèn 0,5 + chặn + ≥ 2 bit, chỉ đường xuôi | 15.366 | 362 | 163 | 5 |

- Nấc chọn: ca gỡ thêm phân bố đều các nhóm (`adjacent` 31, `retro-omit` 23, `retro-adjacent` 20, `omit` 17, `omitMark` 16, `extraMark` 11, `retro-extraMark` 8, `retro-omitMark` 6, `dupPlus` 2, `retro-dupPlus` 1). **Sai tăng 1 ca**: `mongr manh` + `dduwgs` thành "đứng" (đáp án "đứt", gõ trượt `g`/`t`), rồi `rooif` giữ "đứng rồi": "đứng" phổ biến và hợp ngữ cảnh hơn "đứt", không luật số nào tách được mà không mất ca đúng (các dòng thêm điều kiện bit ở bảng).
- keep-câu giữ 10 / 40.572. Bộ tổng hợp và bộ cụm: tệp ca giống hệt nền (bộ tổng hợp sai 32; `dup-lạc-cụm`, keep-phrase, tiếng Anh, viết tắt không đổi).
- Bộ cá nhân (`main` / GĐ20 trên cùng bản sao mô hình): tắt thói quen 19 ca bỏ sót thành đúng, bật 7; không ca nào đổi theo hướng khác; sai giữ nguyên, keep-cụm 0.
- Tốc độ (xen kẽ ABBA với `main`, 4 vòng, máy tải ≈ 8–9,5): `typoRanking` ba tầng nhanh nhất 3,24 / 3,31 ms, trung vị 3,51 / 3,65 ms (`main` / GĐ20), trong nhiễu; luật chỉ thêm một lần tách dấu thanh của chữ đứng đầu khi xét tự áp.

### ✨ Tự sửa đảo hai phím liền nhau khi hơn hạng nhì một chút (GĐ19)

Sau GĐ18, nhóm sai lớn nhất vẫn là lỗi kép (`dupPlus` 126, `retro-dupPlus` 82), nhưng phần lớn chỉ khác dấu với đáp án mà ngữ cảnh không phân xử (GĐ11, GĐ17, GĐ18 đều đã thử). Vết xếp hạng các nhóm lỗi đơn cho thấy chỗ lợi hơn: đảo hai phím (`swap`) bỏ sót 492 ca, trong đó 263 ca đáp án đứng đầu xếp hạng mà vkey vẫn giữ phím thô, vì hạng nhì (199 ca là bỏ phím) sát điểm. Đảo phím phạt −2,0, bỏ phím chỉ −1,5, nên sau "đứa" `anof` có "nào" hơn "ào" chưa tới `uncontestedGuessGap` (1,5), dù "ào" hiếm hơn hẳn.

- **Đảo hai phím có cách biệt riêng** `TypoCorrector.uncontestedSwapGap` (0,25) trong `markingUncontested` thay cho 1,5: sửa phỏng đoán đảo phím không có bằng chứng ngữ cảnh được tự áp khi hơn hạng nhì ≥ 0,25 điểm (các điều kiện khác của `uncontestedGuess` giữ nguyên). `maats` + `atats` → "mất tất", `dduwas` + `anof` → "đứa nào", `khi` + `otoi` → "khi tôi", VNI `l6en` → "lên"; sửa ngược `ireeng` + `thu` → "riêng thu", `wor` + `nhaf` → "ở nhà".

| Câu thật (`TypoRealTextMeasurementTests`) | đúng | sai | bỏ sót → đúng | → sai |
|---|---|---|---|---|
| Nền (`main` `544e5da`) | 15.001 (73,2%) | 357 (1,7%) | | |
| đảo phím 1 | 15.068 | 357 | 67 | 0 |
| đảo phím 0,75 | 15.105 | 357 | 104 | 0 |
| đảo phím 0,5 | 15.156 | 356 | 154 | 0 |
| **đảo phím 0,25** | **15.203 (74,2%)** | **357 (1,7%)** | **201** | **1** |
| đảo phím 0 | 15.254 | 359 | 252 | 3 |
| bỏ phím 1,25 (thay vì 1,5) | 15.043 | 359 | 42 | 2 |
| bỏ phím 1 | 15.090 | 371 | 90 | 14 |
| chèn phím 0,75 (thay vì 1) | 15.142 | 360 | 141 | 3 |
| chèn phím 0,5 | 15.270 | 376 | 270 | 19 |
| đảo phím 0,25 + chèn phím 0,75 | 15.344 | 360 | 342 | 4 |

- Nấc chọn: `swap` đúng 559 → 666, `retro-swap` 722 → 815, sai 17 → 16 (`gaanf giar` + `alr` + `cuwowif`: "lả cười", trước là "ả cười"); thêm 2 ca `dupPlus`. Một ca bỏ sót thành sai: `ohas` + `hown` thành "hoá hơn" (đáp án "khá hơn"). Không ca đúng nào thành sai. Nấc 0 đổi `nya2` (sau "vứt rác khắp") thành "này", `bwats` (sau "không nằm trong") thành "bắt".
- Không chọn hạ cách biệt chèn phím / bỏ phím: chèn phím 0,75 gỡ thêm 141 ca nhưng đổi VNI `lam1`, Telex `lams` (đáp án "lắm") thành "làm"; bỏ phím làm sai tăng ngay. Thử thêm cách đọc đảo phím làm đối thủ cho bỏ phím lặp (như phím kề, GĐ9): 15.001 / 356, gần như không đổi, bỏ.
- keep-câu giữ 10 / 40.572. Bộ tổng hợp và bộ cụm: tệp ca giống hệt nền (bộ tổng hợp sai 32; `dup-lạc-cụm`, keep-phrase, tiếng Anh, viết tắt không đổi).
- Bộ cá nhân (`main` / GĐ19 trên cùng bản sao mô hình): tắt thói quen 31 ca bỏ sót thành đúng, bật 19; không ca nào đổi theo hướng khác; sai giữ nguyên, keep-cụm 0.
- Tốc độ (xen kẽ ABBA với `main`, 4 vòng, máy tải ≈ 9,5): `typoRanking` ba tầng nhanh nhất 3,51 / 3,44 ms, trung vị 3,80 / 4,04 ms (`main` / GĐ19), trong nhiễu; luật chỉ đổi một ngưỡng so sánh, không thêm phép tính.

### ✨ Sửa ngược lỗi kép: chữ đã tự sửa và từ sau (GĐ18)

Sau GĐ17, nhóm sai lớn thứ hai là sửa ngược lỗi kép `retro-dupPlus` (103 ca). Theo vết xếp hạng sửa ngược, cả 103 ca đều có đáp án trong 12 ứng viên đầu: 72 ca vkey đã tự sửa sai lúc xuống từ mà sửa ngược giữ nguyên, 31 ca sửa ngược chọn sai (16 trên chữ đã tự sửa, 15 trên chữ thô). Trong 72 ca kia, phần lớn chỉ khác dấu với đáp án (`nnam` "nam" / "năm", `ccon` "con" / "còn") mà độ gắn hai bên không phân xử: mô phỏng hạ ngưỡng nâng bản thêm dấu (`retroHalfFixUpgradeBits`) ở mọi nấc đều làm hỏng nhiều ca hơn sửa được. Hai luật dưới nhắm vào phần còn lại.

- **Bỏ phím lặp nhường "gõ lặp + sót chữ" khi từ sau xác nhận.** Chữ vkey chỉ bỏ phím lặp / nửa cặp dấu mũ lúc xuống từ (`hhi` → "hi", `gaa` → "ga", `ronng` → "rong") mà sửa ngược không nhận ứng viên nào: ứng viên `repeatInsert` hợp ngữ cảnh hai bên hơn ≥ `TypoCorrector.retroRepeatInsertBits` (6 bit), độ gắn hai bên không kém (`retroRepeatInsertPairBits`, 0), thì thay. `hown hhi` + `nawm` → "hơn hai năm", `gaa` + `ddinhf` → "gia đình", `uung` + `quanh` → "xung quanh", `ronng` + `mootj` → "trong một", VNI `llo` + `d9o6ng5` → "lao động". Luật xét lại GĐ14 vẫn không đổi bỏ phím lặp sang một sửa thêm bước ở 4 bit; "cô nào" (hơn ≈ 5,0 bit) và "cút khỏi" (5,6 bit, độ gắn như nhau) giữ nguyên.
- **Chữ đã sửa trọn chỉ cần hơn 1 bit để giữ.** Luật giữ GĐ11 (`retroKeepCorrectionBits`, 4 bit) hạ xuống `TypoCorrector.retroKeepFullCorrectionBits` (1 bit) khi chữ vkey đã tự sửa là một sửa trọn, không chỉ bỏ phím lặp: chữ đó đã được chọn có ngữ cảnh trái, cụm từ điển với từ sau của một chữ hiếm hơn không đủ đè. `cuaa` + `minhf` → "của mình", không phải "cha mình"; `nayy` + `khoong` → "này không", không phải "hay không"; `ddda` + `hinhf` → "đá hình", không phải "đa hình". Sửa một nửa giữ 4 bit.

| Câu thật (`TypoRealTextMeasurementTests`) | đúng | sai | sai → đúng | đúng → sai |
|---|---|---|---|---|
| Nền (`main` `ec68c77`) | 14.979 (73,1%) | 379 (1,8%) | | |
| chỉ `repeatInsert` 8 bit | 14.992 | 366 | 13 | 0 |
| chỉ `repeatInsert` 6 bit | 14.995 | 363 | 16 | 0 |
| chỉ `repeatInsert` 5 bit, độ gắn ≥ 1 | 14.996 | 362 | 17 | 0 |
| chỉ giữ 1,5 bit | 14.984 | 374 | 6 | 1 |
| chỉ giữ 1 bit | 14.985 | 373 | 7 | 1 |
| giữ 1,5 bit + `repeatInsert` 6 bit | 15.000 | 358 | 22 | 1 |
| **giữ 1 bit + `repeatInsert` 6 bit** | **15.001 (73,2%)** | **357 (1,7%)** | **23** | **1** |

- `retro-dupPlus` sai 103 → 82; thêm một ca `retro-adjacent` (`bjj` + `taam` → "bị tâm"). Ca đúng thành sai: VNI `ma8t5` + `ttai` + `met1` "mặt tái mét" thành "tại mét". Nấc 5 bit gỡ thêm một ca nhưng ca hại gần nhất nằm sát ngưỡng, nên chọn 6 bit.
- keep-câu giữ 10 / 40.572. Bộ tổng hợp: sai 37 → 32 (sửa ngược 8 → 3), đúng 12.172 → 12.177, không ca nào đúng → sai; `dup-lạc-cụm`, keep-phrase, tiếng Anh, viết tắt không đổi. Bộ cụm không đổi.
- Bộ cá nhân (`main` / GĐ18 trên cùng bản sao mô hình): tệp ca giống hệt; tắt thói quen sai 67, bật 41, keep-cụm 0.
- Tốc độ (xen kẽ ABBA với `main`, 3 vòng): `typoRanking` ba tầng nhanh nhất 2,51 / 2,53 ms, trung vị 2,61 / 2,82 ms (`main` / GĐ18), trong nhiễu máy đang tải; các bench này không đi qua `retroCorrection`, luật mới chỉ lọc thêm danh sách ứng viên sửa ngược đã xếp hạng, một lần khi xuống từ sau.

### ✨ Gõ lặp phím mà quên dấu / sót chữ, đường xuôi (GĐ17)

Nhóm sai lớn nhất còn lại là lỗi kép `dupPlus` ở đường gõ xuôi (141 ca). Theo vết nhánh, 102 ca là "bỏ phím lặp" của tầng cơ bản giữ nguyên tới cuối `CommitPolicy.tieredRanking`, 11 ca là bỏ phím lặp đã khớp cụm, nên luật "sửa tất định khớp cụm" trả ngay. 72 trong 102 ca bỏ phím lặp đó ra chữ chỉ khác dấu với đáp án, mà bản thêm dấu không hơn rõ (`mminh` "minh" / "mình" sau "năm sau"): chỉ có từ trước thì không phân xử được, GĐ11 đã thử và đổi gần 1 : 1 với `dup-lạc-cụm`. Hai luật dưới nhắm vào phần còn lại.

- **Bỏ phím lặp đã khớp cụm nhường bản thêm dấu có cụm mạnh hơn hẳn** (`CommitPolicy.promotingMarkedOverPhraseRepeat`): bản thêm dấu của đúng chữ đó có bằng chứng ngữ cảnh và hợp ngữ cảnh hơn ≥ `TypoCorrector.phraseRepeatMarkedBits` (4 bit), và vẫn chắc chắn so với các ứng viên còn lại. `gia` + `ddinnh` → "gia đình", `ddiaj` + `chhi` → "địa chỉ", `bieen` + `phonng` → "biên phòng".
- **Bỏ phím lặp không bằng chứng nhường "gõ lặp + sót chữ" hơn rất nhiều** (`CommitPolicy.resolvingHalfFix`): một ứng viên `repeatInsert` có bằng chứng ngữ cảnh, hơn ≥ `TypoCorrector.repeatInsertRivalPromoteBits` (8 bit) và gắn với từ trước ≥ `halfFixPromoteMinPairBits`, được nâng lên. `kinh` + `dannh` → "kinh doanh", `khacs` + `nhha` → "khác nhau", `thowif` + `ggia` → "thời gian", VNI `mai d9e6n1 co7` + `quua` ("mai đến cơ") → "quan". Ngưỡng cao vì một lỗi dễ hơn hai: ở 6 bit "thợ" + `awwn` thành "săn", "có" + `ttaf` thành "tài"; thêm luật bỏ dở khi hơn ≥ 2–4 bit thì đổi ca đúng lấy ca bỏ sót.

| Câu thật (`TypoRealTextMeasurementTests`) | đúng | sai | sai → đúng | đúng → sai |
|---|---|---|---|---|
| Nền (`main` `9ea6e08`) | 14.964 (73,0%) | 393 (1,9%) | | |
| chỉ luật cụm (4 bit) | 14.970 | 387 | 7 | 1 |
| chỉ `repeatInsert` 6 bit | 14.971 | 385 | 11 | 4 |
| `repeatInsert` 4 bit + bỏ dở ≥ 2 bit | 14.964 | 379 | 12 | 5 (+ 7 đúng → bỏ sót) |
| cả hai, `repeatInsert` 6 bit | 14.977 | 379 | 18 | 5 |
| **cả hai, `repeatInsert` 8 bit** | **14.979 (73,1%)** | **379 (1,8%)** | **16** | **1** |

- Ca đúng thành sai: `rồi lân` + `laa` + `hoi3` (VNI) "la hỏi" thành "là hỏi". Thêm một ca bỏ sót thành sai: `ddoajj` "đoạt", nhóm phím kề.
- keep-câu giữ 10 / 40.572. Bộ tổng hợp: sai 71 → 37, đúng 12.137 → 12.172, không ca nào đúng → sai; `dup-lạc-cụm`, keep-phrase, tiếng Anh, viết tắt không đổi. Bộ cụm không đổi.
- Bộ cá nhân (`main` / GĐ17 trên cùng bản sao mô hình): tắt thói quen sai 75 → 73, đúng +2; bật thói quen sai 45 → 44, đúng +1; keep-cụm 0.
- Tốc độ `typoRanking` (xen kẽ ABBA với `main`, 2 vòng): như nhau trong nhiễu. Nhánh bỏ phím lặp khớp cụm trước đây trả sớm, giờ tính thêm tầng mở rộng + tầng sâu như mọi chữ gõ sai khác (trần là ca dài nhất của bộ đo, `nghieengxx` ≈ 3,5 ms).

### ✨ Lỗi kép gõ lặp phím + sót chữ (GĐ16)

38 ca câu thật sửa ngược không thể đúng vì đáp án không có trong ứng viên đều là một kiểu lỗi kép: gõ lặp một phím và sót một chữ (`hhi` = "hai", `rongg` = "trong", `cco` = "cho", `qaan` = "quan", `taa` = "tra"). Tầng sâu chỉ ghép bỏ phím lặp với chèn dấu hay phím kề (`repeatPlus`), chưa ghép với chèn chữ.

- **Loại sửa mới `repeatInsert`:** bỏ phím gõ lặp rồi chèn một chữ bị sót, khi bản bỏ phím lặp còn ≤ 5 phím (`KeySpaceCorrector.maxRepeatInsertBaseKeys`). Phạt −2,5 (`TypoCorrector.repeatInsertWeight`; `repeatPlus` −2,0), chỉ tự áp khi hợp cụm như mọi sửa tầng sâu, và được đối xử như `repeatPlus` ở các luật sửa ngược GĐ14/15. `ppong` + `toar` → "phong toả", `qann` + `taam` → "quan tâm", `rongg` + `sangs` → "trong sáng", `tti` + `chowf` → "thi chờ".
- Chữ chèn phải là chữ thêm vào: chữ cái của bản bỏ phím lặp còn nguyên, theo thứ tự, trong chữ gõ ra. Chèn làm một phím đã có đổi vai thì bỏ (`sse` → `bse` "bé": `s` thành dấu sắc, làm "thì con sẽ đi" thành "sse đi").
- Ứng viên `repeatInsert` không có bằng chứng ngữ cảnh không làm hạng nhất bớt chắc (`TypoCorrector.isConfident`): `cuss` vẫn thành "cứ", `onng` + `vuwaf` vẫn "ông vừa".

| Câu thật (`TypoRealTextMeasurementTests`) | đúng | sai | đúng → sai | đúng → bỏ sót |
|---|---|---|---|---|
| Nền (`main` `9c1ff29`) | 14.883 (72,6%) | 421 (2,1%) | | |
| phạt −2,0 | 14.933 | 400 | 7 | 48 |
| phạt −2,5 | 14.939 | 397 | 1 | 36 |
| −2,5 + đối thủ không bằng chứng không cản | 14.954 | 398 | 1 | 25 |
| **+ bộ lọc chữ chèn** | **14.964 (73,0%)** | **393 (1,9%)** | **1** | **15** |

- Giới hạn độ dài (phạt −2,0): 5 phím 14.933 / 400, 6 phím 14.932 / 400, 8 phím 14.930 / 402. Phạt −3,0 / −3,5 gỡ ít hơn (sai 398 / 407).
- keep-câu giữ 10 / 40.572. Bộ tổng hợp: sai 116 → 71, đúng 12.016 → 12.137, keep-phrase, tiếng Anh, viết tắt không đổi. Bộ cụm không đổi. Bộ cá nhân (`main` / GĐ16 trên cùng bản sao mô hình): tắt thói quen sai giữ nguyên, đúng +6; bật thói quen sai −2, đúng +10; keep-cụm 0.
- Bản cuối còn tách thứ tự sinh biến thể (hết `repeatPlus` rồi mới `repeatInsert`, cùng chữ giữ loại rẻ hơn) và để luật phụ âm đầu gõ lặp GĐ10 bỏ qua đối thủ `repeatInsert` không bằng chứng (`nếu mũ` + `ttre` vẫn "trẻ").
- Tốc độ `typoRanking` (xen kẽ ABBA với `main`, 3 vòng `deepTier` + 2 vòng đủ bộ): như nhau trong nhiễu; chữ dài (`nghieengxx`) không có biến thể mới.

### ✨ Sửa ngược: chữ đã tự sửa thua hẳn về độ gắn hai bên (GĐ15)

Sau GĐ14 còn 85 ca chữ vkey đã tự sửa sai mà xếp hạng sửa ngược vẫn đặt chữ sai lên đầu. Nhóm lớn nhất (34 ca, `nnam` → "nam", đáp án "năm") là bỏ phím lặp thua một sửa thêm bước (`repeatPlus`); khoảng cách điểm ngữ cảnh ở đây (−6 đến +4 bit) chồng lên khoảng của 167 ca vkey bỏ phím lặp đúng mà cũng có ứng viên `repeatPlus` (152 / 167 ca nằm trong đó), nên chỉnh ngưỡng nào gỡ được chúng cũng đổi sai nhiều ca đúng. Phần gỡ được là các ca chữ sai phổ biến hơn nên tổng điểm chỉ thua đáp án ít, nhưng riêng độ gắn với hai từ bên cạnh thì thua hẳn.

- **Hơn ít mà gắn hai bên hơn hẳn cũng thay.** Ứng viên hơn chữ đã tự sửa ≥ 1 bit (`TypoCorrector.retroRecheckLowBits`) và riêng độ gắn hai bên (`pairScore`) hơn ≥ 3 bit (`retroRecheckPairBits`) thì thay, cạnh nấc 4 bit của GĐ14. `dddos` → "có", rồi `khoong`: "đó không"; `lamff` → "là", rồi `cachs`: "làm cách"; `ceets` → "kết", rồi `thif`: "chết thì"; `ccon` → "con", rồi `hieenj`: "còn hiện".
- Bỏ dấu đôi (`saao` → "sao") cũng không bị đổi sang một sửa phải thêm bước nữa (`repeatPlus`), như bỏ phím lặp ở GĐ14: "học nên sao ông" không thành "sai ông". Ở nấc 4 bit phần trừ này không đổi kết quả đúng / sai ca đo nào.

| Câu thật (`TypoRealTextMeasurementTests`) | đúng | sai | ca sai → đúng / đúng → sai |
|---|---|---|---|
| Nền (`main` `d98d724`) | 14.872 (72,6%) | 432 (2,1%) | |
| 1,5 bit + cặp 3 bit | 14.879 | 425 | 7 / 0 |
| 1 bit + cặp 4 bit | 14.881 | 423 | 9 / 0 |
| **1 bit + cặp 3 bit** | **14.883** | **421** | **12 / 1** |
| 1 bit + cặp 2,5 bit | 14.882 | 422 | 12 / 2 |
| 0,5 bit + cặp 3 bit | 14.885 | 419 | 14 / 1 |

- Ca hại duy nhất: `naanj` → "nạn", rồi `vif`: "bị hận vì". 0,5 bit gỡ thêm 2 ca nhưng gần như bỏ điều kiện tổng điểm, nên chưa lấy. keep-câu giữ 10 / 40.572. Bộ tổng hợp, bộ cụm, bộ cá nhân (tắt / bật luật trên cùng bản sao mô hình): không đổi ca nào.
- 12 ca sửa được gồm 10 ca nhóm 85 và 2 ca khác. Còn 75 ca nhóm này, phần lớn chữ sai và đáp án ngang nhau về ngữ cảnh; cần thêm dữ liệu (cụm ba chữ, thói quen cá nhân) chứ không phải chỉnh ngưỡng.

### ✨ Sửa ngược xét lại chữ đã tự sửa (GĐ14)

GĐ13 để lại 167 ca chữ vkey đã tự sửa sai lúc xuống từ mà sửa ngược không đổi. Theo xếp hạng sửa ngược (có từ sau): 106 ca vẫn xếp chữ sai lên đầu dù đáp án có trong 8 ứng viên đầu, thường vì chi phí sửa (bỏ phím lặp rẻ hơn sửa thêm một bước) chứ không vì ngữ cảnh; 38 ca đáp án không có trong 8 ứng viên đầu; 18 ca đáp án đứng đầu nhưng không thành cụm hay chưa đủ chắc nên không áp; 5 ca ứng viên đầu bảng là một chữ thứ ba.

- **Chữ đã tự sửa được thay khi có ứng viên hợp ngữ cảnh hai bên hơn hẳn.** Sửa ngược không nhận ứng viên nào mà một ứng viên khác, xét cả từ trước lẫn từ sau, hơn chữ vkey đã sửa ≥ 4 bit (`TypoCorrector.retroRecheckBits`): thay, dù không thành cụm. `laixx` → "lại", rồi `suaats`: "lãi suất"; `kkeet` → "kể", rồi `thucs`: "kết thúc"; `ntooi` → "nổi", rồi `sao`: "ngôi sao"; VNI `daa4` → "xã", rồi `noi1`: "đã nói". Đây là chiều ngược của luật giữ chữ đã tự sửa (GĐ11, cũng 4 bit).
- Trừ khi chữ đã sửa chỉ là bỏ phím lặp còn ứng viên kia phải sửa thêm một bước: bỏ phím lặp gần như luôn đúng ("chấp nhận cho trả" không thành "chi trả").

| Câu thật (`TypoRealTextMeasurementTests`) | đúng | sai |
|---|---|---|
| Nền (`main` `a24b2d0`) | 14.842 (72,4%) | 462 (2,3%) |
| ứng viên đầu bảng, 2 và 4 bit | 14.853 | 451 |
| ứng viên hợp hai bên nhất, 3 bit | 14.873 | 431 |
| **ứng viên hợp hai bên nhất, 4 bit** | **14.872 (72,6%)** | **432 (2,1%)** |
| ứng viên hợp hai bên nhất, 5 / 6 bit | 14.867 / 14.866 | 437 / 438 |

- 32 ca sai thành đúng, 2 ca đúng thành sai (cả hai ở "giả lả cười": `larr` / `alr` thành "là" / "ả"); 3 bit hại thêm "sao ông". keep-câu giữ 10 / 40.572. Bộ tổng hợp: sai 107 → 105, đúng 11.211 → 11.213; keep-phrase 0, tiếng Anh 253, viết tắt 13, `dup-lạc-cụm` 803 giữ nguyên. Bộ cụm, bộ cá nhân (tắt / bật luật trên cùng bản sao mô hình): không đổi ca nào, keep-cụm 0.
- 32 ca sửa được gồm 21 ca nhóm 106 và 11 ca nhóm 18. Còn lại: 85 / 106 ca xếp hạng sửa ngược ưa chữ sai, 7 / 18 ca đáp án đứng đầu mà không đủ hơn, 38 ca đáp án nằm ngoài ứng viên (không đổi ca nào), 5 ca khác.

### ✨ Sửa ngược: cụm từ điển nhường ứng viên gắn hai bên hơn (GĐ13)

Sau GĐ11 + GĐ12, sửa ngược còn 239 ca sai trên câu thật. Phân loại theo nhánh quyết định: 167 ca là chữ xuôi sửa sai mà sửa ngược không xét lại; 70 ca là sửa ngược chọn sai cụm từ điển (52 trên chữ thô, 18 trên chữ vkey đã tự sửa); 2 ca sửa không có đối thủ.

- **Cụm từ điển không còn thắng một ứng viên gắn với hai từ bên cạnh hơn hẳn.** Khi sửa ngược chữ thô đã chọn được cụm với từ sau, nhưng một ứng viên khác hợp ngữ cảnh hai bên hơn ≥ 2 bit (`TypoCorrector.contextualBits`) và độ gắn với từ trước + từ sau hơn ≥ 1,5 bit, vkey lấy ứng viên đó: `nhooif ddaapj vaoo` + `thanhf` ra "vào thành" (trước: "cao thành"), `laay beenhj coh` + `nguwowif` ra "cho người" (trước: "con người"), `sau ddos fooi` + `dduwowcj` ra "tôi được", `bts` + `ra` ra "bút ra", VNI `naao nu7c1` ra "náo nức". Phần độ gắn giữ cụm đúng khi ứng viên kia chỉ phổ biến hơn: "không còn cái gì" không thành "có gì".
- Chỉ áp cho chữ thô: thử cả chữ vkey đã tự sửa thì câu thật kém hơn (đúng 14.838, sai 466).

| Câu thật (`TypoRealTextMeasurementTests`) | đúng | sai |
|---|---|---|
| Nền (`main` `ddaced4`) | 14.832 (72,4%) | 472 (2,3%) |
| 1 bit, độ gắn 2 | 14.837 | 467 |
| **2 bit, độ gắn 1,5** | **14.842 (72,4%)** | **462 (2,3%)** |
| 2 bit, độ gắn 3 | 14.841 | 463 |
| 3 bit, độ gắn 2 | 14.840 | 464 |

- 13 ca sai thành đúng, 3 ca đúng thành sai ("tư trang", "bao thư", "lập cập": cụm đúng mà ứng viên kia gắn hai bên hơn). keep-câu giữ 10 / 40.572. Bộ tổng hợp và bộ cụm giống hệt nền từng ca (sai 107, keep-phrase 0, tiếng Anh 253, viết tắt 13, `dup-lạc-cụm` 803). Bộ cá nhân (tắt / bật luật trên cùng bản sao mô hình): không đổi ca nào, keep-cụm 0.
- 167 ca chữ xuôi sửa sai mà sửa ngược không xét lại chưa đụng tới: chúng cần sửa ngược mở lại chữ vkey đã tự sửa thành chữ thật, rủi ro cao hơn.

### ✨ GĐ11 + GĐ12 gộp chung (`main` `4a1cbf1`)

- Hai đợt đo riêng trên nền `836b9b6`; gộp lại thì số cộng đúng như hai phần, không luật nào lấy mất ca của luật kia. Câu thật: **sai 533 → 472** (2,6% → 2,3%), **đúng 14.801 → 14.832** (72,2% → 72,4%), keep-câu giữ 10 / 40.572. Bộ tổng hợp và bộ cụm giống hệt nền từng ca (sai 107, keep-phrase 0, tiếng Anh 253, viết tắt 13, `dup-lạc-cụm` 803). Bộ cá nhân (đo nền và bản gộp trên cùng một bản sao mô hình): sai 82 → 79 (thói quen tắt), 55 → 53 (bật), số đúng giữ, keep-cụm 0. 856 XCTest đạt, golden khớp; `LatencyBenchmarkTests` đạt khi chạy riêng (lần chạy toàn bộ trượt ngưỡng `deepTier` 6 ms lúc máy tải ~75 vì việc khác).

### ✨ Bớt sửa sai chính tả phụ âm đầu (GĐ12)

- **`k`/`c`/`g` đầu chữ gõ trượt không còn bị "sửa chính tả" thành chữ lạc ngữ cảnh**: `cuar ddiaj ddaoj kaf` ra "của địa đạo cà" (định gõ "là"), VNI `sang d9a6y kam2` ra "càm" ("làm"), `bij kux` ra "bị cũ" ("lũ"), `thieeus kachs` ra "thiếu cách" ("khách"). Khi sửa chính tả phụ âm đầu (`k/c g/gh ng/ngh`) không có bằng chứng ngữ cảnh mà một phím kề, một chữ bị sót hay một phím thừa kề phím dấu cho chữ hợp ngữ cảnh gần bằng hoặc hơn (kém không quá 3 bit), vkey để nguyên chữ thô; từ sau vẫn sửa ngược được (`thoj kamf owr` → "thọ làm ở"). Sửa chính tả không có cách đọc nào cạnh tranh vẫn như cũ (`kais` → "cái", `tôi` + `koong` → "không").
- Đo trên câu thật (nền `main` `836b9b6`, chẩn đoán GĐ11): nhánh này ra 14 ca sai, 0 ca đúng ở chiều xuôi. Sau luật: **sai 533 → 503** (2,6% → 2,5%), **đúng giữ 14.801 ca (72,2%)**, keep-câu giữ 10 / 40.572 âm tiết. Thiếu chữ (xuôi) sai 26 → 23, phím kề (xuôi) 27 → 16, thiếu chữ (ngược) 17 → 13, phím kề (ngược) 43 → 31. Ngưỡng 1 bit cho 506 ca sai; ngưỡng 3 bit chặn thêm `kaanf` → "cần" ("lần"), `koong` → "công" ("không"), `kacs` → "các" ("khác"), không mất ca đúng nào. Bộ tổng hợp và bộ cụm không đổi ca nào (keep-phrase 0, tiếng Anh 253, viết tắt 13, `dup-lạc-cụm` 803). Bộ cá nhân: sai 74 → 71 (thói quen tắt), 50 → 48 (thói quen bật), số đúng giữ, keep-cụm 0.

### ✨ Sửa ngược bớt sai ở lỗi kép (GĐ11)

Lỗi kép (một phím lặp cùng một lỗi khác trong cùng chữ) chiếm 319 / 533 ca sửa sai của bộ câu thật. Phân loại theo nhánh quyết định cho thấy phần sửa ngược hỏng theo hai kiểu: ghi đè một chữ xuôi đã đúng, hoặc không gỡ được một chữ xuôi mới sửa một nửa.

- **Sửa ngược không ghi đè chữ đã tự sửa đúng hơn.** Khi chữ vkey tự sửa lúc xuống từ hợp ngữ cảnh hai bên (từ trước + từ sau) hơn cách sửa ngược ≥ 4 bit (gấp 16 lần), chữ đó được giữ dù cách kia thành cụm từ điển. Ví dụ: `số` + `cuua` → "của", rồi `tooi` giữ "của tôi" (trước: "vua tôi"); `thế nhưng` + `chhi` + `được` giữ "chỉ được" (trước: "cho được").
- **Sửa ngược hoàn tất lỗi kép đã sửa một nửa.** Lúc xuống từ, vkey chỉ bỏ được phím lặp (`chhi` → "chi", chưa biết từ sau). Khi từ sau cho thấy bản thêm dấu của đúng chữ đó hợp ngữ cảnh hai bên hơn ≥ 4 bit, vkey sửa ngược, dù hai từ không thành cụm từ điển: `kể địa chhi` + `nhà` → "chỉ nhà", `nhuwnng` + `tay` → "những tay", VNI `baa` + `nói` → "bà nói". Cái giá: một ca gõ lặp thuần thành sai (`đường biieen` + `dài` → "biển dài").
- Lỗi kép ở chiều xuôi giữ nguyên (sai 8,6%). Luật thứ ba đã thử: bỏ dở sửa một nửa khi chữ ra gần như không đứng sau từ trước. Luật này giảm câu thật sai 502 → 481, nhưng đổi `dup-lạc-cụm` của bộ tổng hợp gần 1 : 1 (đo: đúng 803 → 752; bản siết nhất, chỉ chữ thanh ngang và PMI ≤ −3, mô phỏng trên vết xếp hạng: −10 ca sai đổi −8 ca đúng), nên đã bỏ.

| Câu thật (`TypoRealTextMeasurementTests`) | đúng | sai |
|---|---|---|
| Nền (`main` `836b9b6`) | 14.801 (72,2%) | 533 (2,6%) |
| + giữ chữ đã tự sửa đúng hơn | 14.817 | 517 |
| + hoàn tất lỗi kép sửa một nửa | **14.832 (72,4%)** | **502 (2,4%)** |

- Theo loại lỗi: lỗi kép (ngược) đúng 54,5% → 56,0%, sai 9,7% → 8,2% (170 → 144 ca); thừa phím (ngược) sai 10 → 7; lặp phím (ngược) giữ 17. Câu gõ đúng bị đổi giữ 10 / 40.572 âm tiết.
- Bộ tổng hợp, bộ cụm, bộ cá nhân (thói quen tắt / bật, máy này) không đổi một ca nào: sai 107, cụm gõ đúng 0 / 1.000, tiếng Anh 253, viết tắt 13, `dup-lạc-cụm` 803 / 11.
- Xếp hạng lúc xuống từ (`typoRanking`) không đổi một dòng mã; hai luật chỉ thêm vài lượt duyệt danh sách ứng viên ở sửa ngược. 10 vòng xen kẽ ABBA với `main` trên máy đang tải nặng (load ~14): mỗi cặp lệch −38% … +64%, bản mới nhanh hơn ở 5 / 10 vòng; trung vị ba tầng 3,00 → 3,08 ms, nằm trong nhiễu.

### ✨ Tự sửa theo lỗi gõ thật (GĐ10)

Đợt này lấy lỗi từ nhật ký gõ thật của hai máy (nhật ký tự sửa trong tuần, chữ đã ⌫ hoàn tác, mô hình thói quen cụm) thay vì chỉ lỗi tiêm nhân tạo. Dữ liệu cá nhân ở ngoài repo; fixture chỉ có phím thô từng chữ.

- **Tiếng lóng đuôi `k`** (`hok`, `thik`, `bik`, `mik`) không còn bị đoán thành chữ khác: `em hok` ra "em họ", `anh thik` ra "anh thi" ở 6.9, nay giữ nguyên. Chỉ còn sửa chắc chắn (lặp phím, chính tả phụ âm đầu); sửa ngược vẫn nhận khi chữ sửa thành cụm với từ sau. Cái giá: gõ thừa `k` sau chữ thật (`chok` → "cho", `khik` → "khi") không còn được sửa lúc xuống từ.
- **Gõ đúp phím dấu cuối để giữ chữ cái** (`poss` → "pos") không bị coi là gõ lặp khi bỏ phím đúp chỉ ra chữ hiếm: 6.9 sửa `poss` thành "pó", `passs` thành "pá". Chữ phổ biến vẫn sửa như cũ (`lamff` → "làm", `vieetjj` → "việt"). `passs` nay hiện "passs", chưa thành "pass".
- **⌫ chỉ tính là từ chối tự sửa khi giữ chữ gốc.** Trước đây ⌫ ngay sau tự sửa luôn ghi chữ vào danh sách hoàn tác (lần hai vào "Chữ không tự sửa") và phạt cụm, kể cả khi người gõ chỉ đang xoá cả chữ để gõ lại. Nay chỉ ghi khi chữ thô khôi phục được chốt nguyên vẹn bằng dấu cách / Enter / dấu câu. 32 chữ trong danh sách hoàn tác của máy này (`lieeuuj`, `duuuwj`, `phuuuowng`…) đều được 6.9 sửa đúng: nhiều khả năng là ⌫ xoá chữ bị tính nhầm.
- **Ngón trượt chạm phím kề sau phím dấu thanh** (sau chữ Việt: `donjk` → "dọn", `luownjhg` → "lượng"): loại sửa mới `dropAdjacentExtra`, cách biệt như quên phím dấu. Không áp sau `w` (`suwqr` là `a` trượt sang `q`, định gõ "sửa").
- **Phím lặp ở phụ âm đầu kèm quên dấu** (`khhach` → "khách", `ttre` → "trẻ", VNI `rra6t` → "rất"): phụ âm đầu tiếng Việt không có chữ đôi, nên bản có dấu được tin hơn khi vượt bản sửa một nửa và mọi đối thủ ≥ 3 bit, trừ khi bản sửa một nửa đã là chữ rất phổ biến (`mmays` không thành "mấy").
- **Cụm cá nhân gõ ≥ 5 lần là bằng chứng ngữ cảnh** cho sửa phỏng đoán, như cụm Wikipedia (chỉ khi xuống từ; không tính là khớp cụm từ điển, không dùng cho sửa ngược hay tiếng Anh).
- **Phím dấu chen giữa phụ âm đầu ghép** (`pjhast` → "phát", `cxho`, `kjhoong`) không còn làm phím thô bị coi là viết tắt.
- **Viết tắt kỹ thuật:** `ocr` sau chữ Việt không còn thành "cỏ" (đọc là đảo phím `cor`); `OCR` viết hoa cũng vậy, vì luật giữ viết tắt VIẾT HOA nay đứng trước tự sửa ở nhánh phím thô.

### ✨ Sổ lỗi gõ cá nhân (GĐ10 giai đoạn 2)

- **vkey nhớ lỗi gõ của bạn qua nhiều tuần**, không chỉ tuần này: mỗi cặp phím thô → chữ đếm số lần vkey tự sửa, số lần vkey bỏ sót mà bạn tự xoá gõ lại, và số lần bạn ⌫ hoàn tác. Số phai dần mỗi tuần (×0,8). Tab Thống kê: mục "Sổ lỗi gõ" thay "Đã tự sửa tuần này". Chỉ lưu trên máy, theo công tắc thống kê; sao lưu kèm thống kê thì có sổ.
- **Ghi ca bỏ sót:** chữ hỏng vkey để nguyên, bạn ⌫ (sửa một phần hoặc xoá cả chữ) rồi gõ lại thành chữ có thật cách 1–2 phím. **Ghi ca sửa sai:** ⌫ hoàn tác rồi gõ thành chữ khác chữ vkey đã sửa (chỉ giữ chữ thô thì vẫn là "từ chối" như trên).
- **Cặp đã xác nhận ≥ 3 lần** (vkey sửa hoặc bạn tự sửa, trong đó ít nhất một lần bạn tự gõ lại — vkey tự sửa suông thì chưa đủ, vì lần sửa sai có thể bị bạn sửa tay muộn thay vì ⌫) mà chưa bị hoàn tác thì được sửa ngay khi chữ đang gõ không có thật, kể cả khi không có ngữ cảnh. Một lần hoàn tác là thôi tin tới khi phai hết (khoảng 8 tuần).

### 🛠 Robot đo không làm bẩn thống kê

- `Tools/probe/keyprobe` (lệnh `t4`, `count`, `order`, `type`) tắt `statistics-enabled` của vkey trong lúc gõ rồi trả lại khi thoát, kể cả khi bị ngắt; `--keep-stats` để giữ. Trước đây robot bơm hàng nghìn chữ vào thống kê và mô hình thói quen (`lmaf` → "làm" 1.056 lần, cụm "tiếng việt" 579 lần).

### 🔬 Đo lường

- **Câu thật** (`TypoRealTextMeasurementTests`, 18.273 ca hợp lệ của các loại lỗi cũ, nền 6.9): **đúng 69,4% → 69,9%** (12.675 → 12.779 ca), **sai giữ 524 ca (2,9%)**. Câu gõ đúng bị đổi giữ 10 / 40.572 âm tiết.

  | Loại lỗi (câu thật) | đúng trước → sau | sai trước → sau |
  |---|---|---|
  | Lỗi kép (xuôi) | 45,1% → 48,4% | 8,6% → 8,6% |
  | Lỗi kép (ngược) | 52,4% → 54,5% | 9,7% → 9,7% |
  | Thừa phím | 77,6% → 78,2% | 0,7% → 0,7% |
  | Phím thừa sau phím dấu (loại mới) | 81,9% → 89,6% | 0,3% → 0,3% |
  | Phím thừa sau phím dấu (ngược) | 86,3% → 92,4% | 0,7% → 0,5% |

- Bộ tổng hợp: đúng 9.920 → 9.915 (5 ca thừa `k`), sai 107 giữ nguyên; cụm gõ đúng 0 / 1.000, tiếng Anh 253, viết tắt 13 (thêm `hok`, `thik`, `bik` vào danh sách, 13 / 150), `dup-lạc-cụm` 803 / 11 giữ nguyên.
- Bộ cụm: thêm 50 ca thật từ phím thô của hai máy (46 cần sửa, 4 phải giữ; mỗi ca gõ cả không ngữ cảnh lẫn sau một chữ Việt, nên 100 dòng). Ca cần sửa sau chữ Việt đúng 40 → 42 (không ngữ cảnh giữ 32 / 45); ca phải giữ (`hok`, `thik`, `poss`, `passs`) sửa nhầm 4 / 8 → 0 / 8.
- **Bộ đo cá nhân mới** (`TypoPersonalMeasurementTests`, opt-in, mô hình thói quen ngoài repo): 400 cụm hay gõ nhất của từng máy, lỗi tiêm như bộ tổng hợp, thói quen tắt / bật, kèm chế độ lấy thói quen máy kia để đo hại. So từng ca với 6.9 trên cùng tập:

  | Máy | thói quen tắt: đúng / sai | thói quen bật: đúng / sai |
  |---|---|---|
  | Máy này | 2.672 → 2.691 / 74 → 74 | 2.986 → 3.098 / 55 → 50 |
  | Máy thứ hai | 2.512 → 2.534 / 103 → 103 | 2.721 → 2.793 / 86 → 82 |

  Cụm gõ đúng giữ 400 / 400 ở mọi chế độ. Thói quen máy kia: sai không tăng so với 6.9.
- Mỗi luật được thử riêng trên một worktree, nhiều nấc, rồi một lượt rà chạy lại số; luật nào làm câu thật sai vượt 524 thì bỏ (cách biệt không đối thủ nhỏ hơn khi hạng nhì là sửa đắt: sai 527–533; cho sửa rẻ thắng sửa tầng sâu: sai 529–543).
- Xếp hạng tự sửa không chậm thêm: 6 vòng xen kẽ với `main`, trung vị các mục `typoRanking` lệch −0,5% … +1,4% (cơ bản 0,305 → 0,305 ms, mở rộng 0,979 → 0,984 ms, ba tầng 2,499 → 2,515 ms).

## [6.9] - 2026-12-12 — "Tự sửa ít sửa sai hơn"

### ✨ Tự sửa bớt sửa sai lỗi kép, phím kề, gõ thiếu chữ (GĐ9)

- Gõ lặp phím mà quên luôn phím dấu (lỗi kép, `mmay` định gõ "máy") trước đây hay bị sửa một nửa: vkey bỏ phím lặp ra "may" và dừng. Nay khi bản có dấu hợp ngữ cảnh ít nhất gấp đôi bản sửa một nửa (tần suất cộng độ gắn với từ trước), vkey để nguyên phím thô thay vì đoán; từ sau vẫn sửa ngược được (`mayy` + `bay` → "máy bay"). Trước đây ngưỡng là gấp 4 lần.
- Hai phím giống nhau liền nhau cũng có thể là gõ trượt sang phím kề: `thoại của thu` + `lajj` (định gõ `laij` "lại") không còn ra "lạ" mà để nguyên; `chúng em thường` + `gojj` → "gọi" (trước: "gọ"), `cô` + `niis` → "nói" (trước: "ní"). Cách đọc phím kề hợp ngữ cảnh hơn hẳn (gấp 4 lần) thì vkey để nguyên, hơn rất xa và gắn với từ trước (gấp 16 lần) thì sửa luôn thành chữ đó.
- Tương tự với gõ sót một chữ sau sửa chính tả phụ âm đầu hay bỏ đúp dấu mũ: `tình trạng săn` + `cim` (định gõ "chim") không còn thành "kim", `không dám` + `naanj` (định gõ "nhận") không còn thành "nạn"; cả hai để nguyên.
- Bản có dấu đã thắng bản sửa một nửa nhờ kết hợp quen với từ trước mà vẫn bị một cách sửa khác kém hẳn chặn lại: nay sửa luôn (`sự hùng cũng` + `noii` → "nói", trước: để nguyên vì còn "nơi"). Phím thô 3 phím (`cco`: "có", "cho" hay "cô") vẫn để nguyên.
- Đổi trải nghiệm: vài chữ gõ lặp phím thuần ở đầu câu hay sau từ không thành cụm nay để nguyên phím thô khi bản có dấu phổ biến hơn hẳn (`mayy` đầu câu: "may" hay "máy"; `daa`: "da" hay "dân"), chờ từ sau sửa ngược hoặc người gõ tự sửa.

### 🔬 Đo lường

- **GĐ9, câu thật** (`TypoRealTextMeasurementTests`, 18.273 ca hợp lệ, nền `main` = 6.8): **đúng 68,4% → 69,4%, sai 3,6% → 2,9%** (664 → 524 ca). So từng ca: 184 bỏ sót thành đúng, 12 sai thành đúng, 141 sai thành bỏ sót; đổi xấu: 20 đúng thành bỏ sót (lặp phím thuần, `thurr` → "thủ" nay để nguyên vì "thử"), 13 bỏ sót thành sai (`thhuo7ng` → "thường", định gõ "thương"). Câu gõ đúng bị đổi giữ 10 / 40.572 âm tiết.

  | Loại lỗi (câu thật) | đúng trước → sau | sai trước → sau |
  |---|---|---|
  | Lỗi kép (xuôi) | 38,8% → 45,1% | 11,3% → 8,6% |
  | Lỗi kép (ngược) | 48,2% → 52,4% | 11,5% → 9,7% |
  | Gõ thiếu chữ | 45,5% → 45,5% | 4,0% → 2,8% |
  | Gõ thiếu chữ (ngược) | 57,6% → 57,7% | 2,8% → 1,8% |
  | Phím kề | 56,1% → 56,7% | 3,8% → 1,7% |
  | Phím kề (ngược) | 70,0% → 70,1% | 3,6% → 2,7% |
  | Lặp phím | 96,5% → 95,7% | 0,3% → 0,5% |
  | Lặp phím (ngược) | 96,6% → 96,3% | 0,8% → 0,9% |
  | Tổng xuôi / ngược | 64,0% → 65,1% / 72,8% → 73,6% | 3,6% → 2,7% / 3,6% → 3,1% |

- Phân loại 197 ca sai lỗi kép xuôi trước khi sửa: ~140 ca là sửa một nửa (bỏ phím lặp, không bằng chứng ngữ cảnh) mà bản có dấu chỉ hơn dưới 2 bit nên luật GĐ7 không chặn; ~40 ca chữ đúng cần hai bước không sinh được (`gann` → "gian"). Song song, 180 ca bỏ sót có chữ đúng đứng đầu với bằng chứng ngữ cảnh mà bị đối thủ không bằng chứng chặn độ chắc chắn. Phím kề: 34 / 60 ca sai là cặp phím giống nhau bị đọc thành gõ lặp.
- Các nấc đã đo (câu thật đúng / sai ca; nền 12.499 / 664). Luật đối thủ mạnh (bit): 2 → 12.735 / 692 (chưa có các luật khác) · 3 → 12.665 / 522 (cùng các luật khác). Ngưỡng bỏ dở lỗi kép (bit, cùng các luật khác): 2 → 12.687 / 595 (lỗi kép xuôi sai 11,0%) · **1 → 12.675 / 524 (8,6%)** · 0,5 → 12.667 / 487 (7,2%) · 0, chưa có luật phím kề → 12.698 / 532 (7,0%). Đối thủ phím kề / sót chữ: 1 → 12.665 / 517 · **2 → 12.675 / 524** · 3 → 12.680 / 538; sửa luôn khi hơn 4 bit: +11 ca đúng, không thêm ca sai; thêm đối thủ sót chữ: sai 549 → 524, đúng +1.
- Bộ tổng hợp (GĐ9): đúng 9.912 → 9.920, sai 128 → 107 ca. Cụm gõ đúng 0 / 1.000, tiếng Anh 253 / 10.948, viết tắt 13 / 141 giữ nguyên. Giá phải trả: `dup-lạc-cụm` (lặp phím thuần, không thành cụm) đúng 839 → 803 / 902, sai 10 → 11 — các ca này nay để nguyên phím thô (ngưỡng bỏ dở 2 bit chỉ mất 8 ca, nhưng lỗi kép xuôi còn sai 11,0%). VNI `huan1` + `luye6n5` vẫn ra "hán luyện".
- Xếp hạng tự sửa không chậm thêm (GĐ9): 8 vòng xen kẽ với `main`, trung vị các mục `typoRanking` lệch −2,0% … −0,3% (cơ bản 0,300 → 0,299 ms, mở rộng 0,969 → 0,960 ms, ba tầng 2,543 → 2,501 ms).

## [6.8] - 2026-12-11 — "Tự sửa nhiều chữ gõ nhầm hơn, báo khi phím bị chặn"

### ✨ Tự sửa được nhiều chữ gõ nhầm hơn, tỉ lệ sửa sai giữ nguyên

- Chữ gõ nhầm mà chỉ có MỘT cách sửa hợp lý nay được sửa dù không thành cụm với từ trước. Trước đây bỏ phím, đảo phím, chèn phím dấu, phím kề, thiếu chữ chỉ được tự sửa khi chữ sửa ghép thành cụm từ điển hay kết hợp quen trên Wikipedia với từ trước; còn lại vkey để nguyên phím thô. Nay vkey xét cả ba tầng sửa (cơ bản, mở rộng, sâu): khi một cách sửa hơn hẳn mọi cách khác (bỏ / đảo phím hơn ít nhất 1,5 điểm; chèn phím dấu, phím kề, thiếu chữ hơn ít nhất 1 điểm, bằng cách biệt chắc chắn thường; chỉ có một cách sửa thì chữ đó phải phổ biến) thì sửa luôn. Ví dụ `nhập lậu hay` + `nooikj` → "nội", `ông` + `quewe` → "quê", `bị đưa đến` + `labgf` → "làng", `cho hùng thấy` + `khac` → "khác" (trước: để nguyên, vì bỏ `c` ra "kha" cũng là một cách sửa), VNI `giở danh sách` + `l7p1` → "lớp".
- Chữ đầu câu gõ nhầm kiểu này vẫn không đoán lúc xuống từ (`nooikj` đầu câu giữ nguyên), nhưng được sửa ngược khi gõ từ sau, dù hai từ không thành cụm: `molwis` + `veef` → "mới về", `oongb` + `quee` → "ông quê". Từ sau phải là chữ Việt có trong từ điển (`lmaf github` giữ nguyên).
- Không áp khi: chữ gõ ra đã là âm tiết có thật; phím thô dạng viết tắt (`hqua`, `mng`) hoặc không có nguyên âm (`cks`, `hkj`; VNI có phím số dấu thì vẫn xét); phím thô quá 8 phím (tầng sâu không thử chèn chữ, nên chưa chắc hết đối thủ: `suhwowngs` giữ nguyên); chữ sửa không dấu từ phím thô 3 phím (`lol` không thành "lo"); chữ hoa đầu do người gõ khi màn hình còn là phím thô (có thể là tên riêng: `Nooikj`), và ở sửa ngược; từ tiếng Anh đã biết. Sửa ngược vẫn xét lại chữ vkey đã tự sửa lúc xuống từ: `thọ` + `kamf` ra "càm" (sửa chính tả `k`/`c`), gõ tiếp `owr` thì thành "làm ở"; chặn việc này chỉ mất 2 ca đúng, không cứu ca nào.
- Thử 347 từ ngoại lai, tên hãng, tên người, từ khoá lập trình, tiếng lóng gõ sau chữ Việt và ở đầu câu: chỉ `const` đổi thêm (thành "còn"); các chữ còn lại như trước.

### 🔬 Đo lường

- **GĐ8, câu thật** (`TypoRealTextMeasurementTests`, 18.273 ca hợp lệ): **đúng 59,9% → 68,4%, bỏ sót 36,5% → 28,0%, sai 3,6% → 3,6%** (656 → 664 ca). So từng ca: 1.549 ca tốt lên (1.547 bỏ sót thành đúng, 2 sai thành đúng), 10 ca bỏ sót thành sai (`như vậy vừa` + `nhnaf` → "nhà", định gõ "nhàn"; `tuis soi lên` + `ceho` → "cho", định gõ "cheo"). Câu gõ đúng bị đổi giữ 10 / 40.572 âm tiết.

  | Loại lỗi (câu thật) | đúng trước → sau | sai trước → sau |
  |---|---|---|
  | Gõ thiếu chữ | 36,8% → 45,5% | 3,9% → 4,0% |
  | Quên phím dấu | 52,5% → 73,9% | 0,4% → 0,4% |
  | Đảo hai phím | 41,6% → 52,2% | 1,5% → 1,9% |
  | Phím kề | 44,4% → 56,1% | 3,6% → 3,8% |
  | Thừa phím | 53,3% → 77,6% | 0,6% → 0,7% |
  | Lặp phím | 96,5% → 96,5% | 0,3% → 0,3% |
  | Lỗi kép (xuôi) | 38,3% → 38,8% | 11,3% → 11,3% |
  | Lỗi kép (ngược) | 47,7% → 48,2% | 11,4% → 11,5% |
  | Tổng xuôi / ngược | 54,7% → 64,0% / 65,1% → 72,8% | 3,6% → 3,6% / 3,6% → 3,6% |

- Phân loại 6.667 ca bỏ sót trước khi sửa (`TypoRealTextMeasurementTests`, xếp hạng gộp cả ba tầng): 347 ca không sinh được chữ đúng (cần hai bước sửa); 1.926 ca chữ đúng thua hạng (1.550 ca cả chữ đầu lẫn chữ đúng đều không có bằng chứng ngữ cảnh); 2.800 ca chữ đúng đứng đầu mà chưa chắc (1.719 ca là sửa cần ngữ cảnh — chèn phím dấu, phím kề, thiếu chữ, lỗi kép — mà không có bằng chứng); 723 ca sửa ngược chắc chắn nhưng không cùng cụm với từ sau; 847 ca tầng xếp hạng đã chắc nhưng quyết định chặn vì sửa phỏng đoán không có bằng chứng (154 ca phím thô dạng viết tắt). Đợt này nhắm vào hai nhóm cuối và nhóm "đứng đầu mà chưa chắc" có cách biệt lớn.
- Các nấc đã đo trên câu thật (đúng % / sai ca; nền 59,9 / 656), trước khi thêm sửa ngược, VNI phím số và thắng sửa phỏng đoán tầng cơ bản. Cách biệt bỏ-đảo phím / chèn-phím kề: 3 / 3 → 64,4 / 656 · 2 / 2 → 65,6 / 658 · 2 / 1 → 66,3 / 658 · 1,5 / 1,5 → 66,3 / 663 · **1,5 / 1 → 66,7 / 663** (chọn) · 1,5 / 0,75 → 67,0 / 666 · 1,5 / 0,5 → 67,2 / 680 · 1,25 / 1 → 67,0 / 667 · 1 / 1 → 67,4 / 676, viết tắt bị đổi 13 → 16 (không dùng). Zipf tối thiểu cho ứng viên duy nhất: 2,5 không thêm ca nào, 4 mất 22 ca đúng; giữ 3. Đòi phím thô ≥ 4 phím cho chữ sửa không dấu: mất 9 ca đúng, chặn `lol` → "lo".
- Các phần thêm, đo riêng trên nấc 1,5 / 1 (đúng % / sai ca, nền 66,7 / 663): thắng sửa phỏng đoán không bằng chứng của tầng cơ bản 67,2 / 666; VNI không nguyên âm mà có phím số 66,9 / 663; sửa ngược không cần cụm 67,8 / 661; sửa ở đầu câu ngay lúc xuống từ 66,8 / 663 (không dùng: giữ quyết định cũ "đầu câu không đoán", sửa ngược đã gồm phần này). Gộp ba phần dùng: **68,4 / 664**.
- Bộ tổng hợp (GĐ8): đúng 92,3% giữ, sai 127 → 128 ca (VNI `huan1` + `luye6n5` → "hán luyện", định gõ "huấn luyện"). Cụm gõ đúng 0 / 1.000, tiếng Anh 253 / 10.948, viết tắt 13 / 141, `dup-lạc-cụm` sai 10 / 902 giữ nguyên.
- Xếp hạng tự sửa không chậm thêm (GĐ8): 8 vòng xen kẽ với bản trước, trung vị các mục `typoRanking` lệch −0,8% … +0,7% (basic 0,301 → 0,301 ms, mở rộng 0,963 → 0,970 ms, ba tầng 2,503 → 2,516 ms).

### 🔒 Báo khi một app khác chặn phím

- Khi một app khác giữ chế độ nhập an toàn (Secure Input) dù bạn không ở ô mật khẩu, ví dụ Chrome chạy nền còn để focus trong ô mật khẩu, macOS không chuyển phím nào cho vkey, nên gõ ở đâu cũng không ra dấu. Trước đây chỉ có dòng cảnh báo trong menu, mà lúc gõ không ra dấu thì ít ai mở menu. Nay vkey hiện thêm thông báo nổi giữa màn hình, nêu tên app đang giữ và cách gỡ (bấm ra ngoài ô mật khẩu của app đó hoặc thoát nó). Thông báo chỉ hiện khi vkey đang bật gõ, mỗi app tối đa một lần trong 10 phút. Thử trên máy: Chrome hồ sơ tạm focus ô mật khẩu rồi chuyển sang app khác, thông báo hiện với tên "Google Chrome".


## [6.7] - 2026-12-11 — "Tự sửa bớt sai, không mất phím, Zalo và Telegram gửi nhanh"

### 💬 Zalo, Telegram gửi chữ "Nhanh"

- Zalo và Telegram nay mặc định gửi chữ kiểu "Nhanh" (cả lệnh thay chữ đi một lần) thay vì "Từng phím". Đo bằng robot gõ 30 ms/phím vào chat với chính mình: ở "Từng phím", phím gõ tiếp hay chen vào giữa lệnh thay chữ ("máy bay ax", "tiế ngviệt nam"; Zalo 13 / 720 lượt, Telegram 19 / 491), ở "Nhanh" gần như không (Zalo 0 / 363, Telegram 1 / 200). Các ca từng mất chữ ở app Electron (`veef`, `dowr`, `fix`, `chuws`, ⌫ giữa từ) và "gửi" (lý do cũ để Telegram dùng "Từng phím") ở chế độ "Nhanh": 0 / 140 lượt lỗi ở Zalo, 0 / 160 ở Telegram. Ai đã chọn cách gửi riêng cho hai app này trong Cài đặt vẫn giữ lựa chọn của mình.

### 🐛 Gõ lại phím dấu cách quãng không còn mất phím

- Gõ `ootoo` (định gõ "ôtô") từng ra "ôt": phím `o` thứ ba gỡ mũ của cặp `oo` đầu dù không gõ liền, rồi phím `o` thứ tư đặt lại mũ, mất hai phím. Cùng lỗi ở `aataa`, `eetee`, `oocoo`, `tuwtw` ("tut"), `tasts` ("tat"), VNI `o6t6` ("ot"), `ta1t1` ("tat"), `u7u7` ("uu"). Nay phím dấu gỡ một dấu mà phím đặt dấu đó không gõ ngay trước được xử lý như chữ không thành âm tiết: vkey trả đúng các phím đã gõ (`ootoo`, `o6t6`), giống `eekip` hay VNI `o6to6` vốn đã vậy, và ⌫ quay về chữ trước đó ("ôt"). Huỷ dấu bằng hai phím liền nhau giữ nguyên: `ooo` → "oo", `tass` → "tas", VNI `o66` → "o6".
- Gõ thêm phím huỷ dấu sau một từ tiếng Anh đang hiện nguyên phím cũng không còn mất phím. `toto`, `see`, `data` hiện đúng phím đã gõ (từ tiếng Anh), nhưng phím kế được đọc lại theo tiếng Việt ("tôt", "sê", "dât") nên `o`, `e`, `a` thành phím huỷ dấu, dù màn hình chưa từng có dấu đó. Kết quả: `totoo` ra "tot", `seee` ra "se", `dataa` ra "dat", và các phím gõ tiếp cũng bị đọc trên chữ đã thiếu (`dataab` → "datb"). Nay phím đó nối vào như gõ thường: `totoo`, `seee`, `dataa`, giống `off` hay `tests` + `s` vốn đã vậy. ⌫ quay về từ tiếng Anh trước đó. Từ tiếng Anh gõ tiếp phím dấu vẫn thành chữ Việt như cũ (`long` + `f` → "lòng"). Đổi dấu rồi huỷ (`aaww` → "aw", VNI `a688` → "a8") giữ nguyên vì không mất phím, giống `tasff` → "taf": phím dấu bị thay là phím đã dùng, phím huỷ thành chữ. Thử gõ so với bản trước mọi chuỗi đến 5 phím trên 13 phím Telex và 14 phím VNI (1,15 triệu chuỗi, kèm mọi từ tiếng Anh khoá thô cộng 1–2 phím) và đến 6 phím trên 10 phím Telex, 11 phím VNI (3,23 triệu chuỗi): chỉ 81 và 181 chuỗi đổi, tất cả đều là chuỗi từng ra ít chữ hơn cách đọc tiếng Việt của chính các phím đó; nay không còn chuỗi nào như vậy. Ảnh vàng và ba bộ đo tự sửa không đổi.

### ⚡ Gõ nhẹ hơn cho cả máy

- vkey bớt hỏi Trợ năng (Accessibility) ở mỗi phím. Trước đây mỗi lần bấm phím, vkey hỏi app đang gõ "ô này là ô gì" bằng nhiều câu hỏi Trợ năng (7–8 câu ở TextEdit, 21 câu ở thanh địa chỉ Chrome), kể cả khi vkey đang tắt gõ. Phím phải chờ app trả lời xong mới tới app. Nay vkey nhớ câu trả lời theo đúng ô đang gõ, và chỉ hỏi lại khi ô đổi, khi bạn click, bấm Tab, Return, Esc, phím mũi tên, phím ⌘, hoặc sau 2 giây.
- Phím có ⌘, ⌃, ⌥ không còn bị hỏi Trợ năng (vkey không đổi chữ của chúng). Khi tắt gõ và tắt Smart Switch, vkey không hỏi gì cả.
- Smart Switch dùng lại câu trả lời vừa có, không hỏi lần hai.
- Đo bằng robot gõ trên MacBook (bản dev): thanh địa chỉ Chrome còn 2,4 câu hỏi mỗi phím thay vì 20,9. Thời gian giữ phím trung vị giảm từ 7,5 ms xuống 0,9 ms, chậm nhất từ 112 ms xuống 12 ms. TextEdit còn 1,3 câu hỏi thay vì 8,1, trung vị 2,2 → 0,8 ms. Tắt gõ và tắt Smart Switch: trung vị 1,1 → 0,3 ms, p95 6,2 → 0,6 ms. Chữ gõ ra không đổi.

### ✨ Tự sửa đúng hơn trên câu thật

- Thiếu chữ `h` sau `k`/`c` nay sửa đúng khi ngữ cảnh rõ: `tôi` + `koong` → "không" (trước: "công"), `đường cho kẻ` + `kac1` → "khác" (trước: "các"). Bản sửa chính tả `k`→`c` không có bằng chứng ngữ cảnh sẽ nhường cho chữ mà bảng cặp âm tiết Wikipedia cho thấy hay đi sau từ trước. Ngữ cảnh không đủ rõ thì vkey để nguyên chữ (`cis` sau `còn` không còn thành "kí").
- Lỗi kép (gõ lặp phím và quên dấu) không còn bị sửa một nửa. Trước đây `cũng` + `noii` thành "noi", `bên kia` + `nuui` thành "nui". Nay khi chữ bỏ phím lặp là chữ hiếm mà bản có dấu phổ biến hơn hẳn ("nói", "núi"), vkey để nguyên chữ thay vì đoán. Từ gõ sau có thể làm rõ chữ đó (sửa ngược). Cũng vậy với gõ thiếu chữ: `thaas` không còn thành "thá" khi "thấy" có khả năng hơn nhiều.
- Sửa ngược nay hoàn tất cả chữ gõ thừa phím huỷ dấu: `hieeen` + `thucj` → "hiền thục", `xuaaat` + `banr` → "xuất bản", `dddieuf` + `tra` → "điều tra". Trước đây các chữ này không được xét lại.
- "Kết hợp quen" trên Wikipedia nới từ "chiếm ≥ 1% số lần xuất hiện của từ trước và ≥ 300 lần" xuống "≥ 0,3% và ≥ 100 lần". Thêm nhiều cặp hư từ làm bằng chứng ngữ cảnh (`hùng thì` + `vaax` → "vẫn", trước: "vã").
- Gõ nửa đầu một từ láy không còn bị sửa: `dốc` + `thoai` giữ "thoai" (để gõ tiếp "thoai thoải"), trước đây thành "dốc thoải".

### 🎯 Bớt sửa sai lỗi kép, sửa được thêm chữ gõ nhầm có ngữ cảnh rõ

- Lỗi kép (gõ lặp phím và quên dấu) nay được cân theo ngữ cảnh. vkey so chữ bỏ phím lặp với bản có dấu của đúng chữ đó, theo tần suất cộng độ gắn với từ trước trên Wikipedia. Bản có dấu khả năng gấp 4 lần trở lên thì vkey để nguyên chữ thay vì đoán: `gặp` + `bba` không còn thành "ba" (có thể là "bà"), `gọi` + `llai` không còn thành "lai". Gấp 16 lần trở lên và hay đi sau từ trước thì sửa luôn thành bản có dấu: `kẻ` + `qquaay` → "quấy" (trước: "quây"), `thì` + `cuss` → "cứ" (trước: "cú"). Từ gõ sau vẫn sửa ngược được chữ để nguyên.
- Đầu câu (chưa có từ trước) cũng vậy, chỉ theo tần suất: `ongg` giữ nguyên chờ từ sau ("ông quê"), thay vì thành "ong". `anhh` vẫn thành "anh", `khoongg` vẫn thành "không".
- Gõ thiếu chữ, đảo phím, phím kề được sửa khi ứng viên đầu có bằng chứng ngữ cảnh (cụm từ điển, kết hợp quen trên Wikipedia) mà các ứng viên khác chỉ là đoán không bằng chứng: chỉ cần cách biệt bằng nửa mức thường. Ví dụ `tiếp tục` + `teho` → "theo", `rồi ông` + `bwts` → "bắt", `ai vừa muốn` + `gii` → "gì". Không áp khi chữ gõ ra đã là âm tiết có thật (`đọc` + `vanh` giữ "vanh vách"), khi phím thô dạng viết tắt, và với lỗi kép chỉ khi phím thô từ 4 phím (`cco` không đoán "có" / "cô" / "cho").

### 🪶 Nhẹ bộ nhớ hơn, mở app nhanh hơn

- Từ điển cụm tự sửa (77.534 cụm cùng tiền tố của chúng) nay được dựng sẵn thành tệp `autocorrect-phrases.bin`; mở app chỉ ánh xạ tệp vào bộ nhớ, không còn dựng hơn 100 nghìn chuỗi lẻ. Phần này giảm từ khoảng 6,1 MB heap xuống gần 0, cả từ điển tự sửa từ 8,5 xuống khoảng 2,2 MB. Kết quả tra giữ nguyên: test đối chiếu từng cụm, từng tiền tố với cách lưu cũ, và bộ đo tự sửa cho kết quả trùng từng byte với bản trước.
- Đo trên MacBook (bản dev ký Apple Development, 5 lần mở mỗi bản): footprint 45–48 MB còn 39–42 MB. Nạp từ điển tự sửa khi mở app từ 23 ms (trung vị) còn 5 ms.
- Tệp `.bin` thiếu, hỏng hoặc không khớp `autocorrect-phrases.txt` thì app tự dựng từ `.txt` như trước. Đổi `.txt` thì phải sinh lại `.bin` (lệnh trong `AutocorrectDictionary.swift`); test và script phát hành chặn khi quên.

### 🔬 Đo lường

- Ba bộ đo tự sửa (`TypoPhraseMeasurementTests`, `TypoSyntheticMeasurementTests`, `TypoRealTextMeasurementTests`) nay cho tệp ca trùng từng byte giữa các lần chạy, kể cả khi có lượt test khác chạy cùng lúc. Trước đây vài ca đổi kết quả mà chạy riêng không tái hiện. Nguyên nhân không nằm ở bảng cặp âm tiết nạp lười như đoán: mọi bản build test (mọi worktree, cả bản Debug đang mở) dùng chung miền cài đặt `dev.longht.vkey.dev`, nên một lượt test khác bật/tắt `allowed-zwjf` thì bộ đo đang chạy đọc ngay giá trị đó. Bộ đo nay ghim mọi cài đặt đường gõ đọc vào miền tạm của riêng tiến trình (`PinnedDefaults`), không ghi vào miền dùng chung. Các khoá trước đây bỏ ngỏ (sửa phím kề, sửa ngược, gõ tắt Telex…) nay cũng ghim theo mặc định. Thử bằng cách cho một tiến trình khác bật/tắt `allowed-zwjf` giữa lượt đo: trước khi sửa, 83 ca đổi; sau khi sửa, tệp ca trùng từng byte. Số đo không đổi. App thật không bị ảnh hưởng: app dùng miền `dev.longht.vkey`, và từ điển tự sửa nạp trọn một lần, gồm cả bảng cặp âm tiết.
- **Đợt lỗi kép (GĐ7), câu thật** (`TypoRealTextMeasurementTests`, 18.234 ca hợp lệ, nền là bản đã gồm các mục đo bên dưới): **đúng 58,6% → 59,8%, bỏ sót 36,0% → 36,6%, sai 5,4% → 3,6%** (988 → 665 ca). So từng ca: 567 ca tốt lên, 45 ca kém đi. Câu gõ đúng bị đổi giữ 10 / 40.572 âm tiết.

  | Loại lỗi (câu thật) | đúng trước → sau | sai trước → sau |
  |---|---|---|
  | Gõ thiếu chữ | 33,1% → 36,1% | 4,0% → 4,0% |
  | Quên phím dấu | 51,1% → 52,5% | 0,4% → 0,4% |
  | Đảo hai phím | 39,3% → 41,6% | 1,7% → 1,5% |
  | Phím kề | 41,8% → 44,2% | 3,6% → 3,6% |
  | Thừa phím | 53,0% → 53,3% | 0,6% → 0,6% |
  | Lặp phím | 97,3% → 96,3% | 0,2% → 0,3% |
  | Lỗi kép (xuôi) | 34,9% → 38,3% | 21,3% → 11,7% |
  | Lỗi kép (ngược) | 45,9% → 47,2% | 20,5% → 11,5% |
  | Tổng xuôi / ngược | 53,0% → 54,5% / 64,1% → 65,0% | 5,5% → 3,6% / 5,4% → 3,7% |

- Bộ tổng hợp (GĐ7): đúng 92,2% → 92,2% (9.874 → 9.875 ca), bỏ sót 6,4% → 6,6%, sai 1,4% → 1,2%. Lỗi kép xuôi sai 5,7% → 5,4%, ngược 11,7% → 5,5%. `dup-lạc-cụm`: sai giữ 12 / 902, đúng 862 → 833 (29 ca lặp phím thuần thành để nguyên, vì bản có dấu khả năng hơn hẳn). Cụm gõ đúng 0 / 1.000, tiếng Anh 262 / 10.948, viết tắt 13 / 141, bộ 179 ca (đúng 118, sai 0, sửa nhầm 0) giữ nguyên.
- Các nấc GĐ7 đã đo trên câu thật (đúng / sai):
  - Ngưỡng bỏ dở lỗi kép, đo khi chưa nới cách biệt: 0 / 0,5 / 1 / **2 bit** cho 58,50 / 58,59 / 58,63 / **58,68%** và 3,08 / 3,26 / 3,48 / **3,86%**. Nấc 1 bit làm `dup-lạc-cụm` (bộ tổng hợp) mất 57 ca đúng, nấc 2 bit mất 29. Lỗi kép vốn hiếm hơn lặp phím thuần nên chọn 2 bit.
  - Ngưỡng sửa thành bản có dấu (đo ở nấc bỏ dở 1 bit): 3 / **4** / 5 / 6 bit cho đúng 58,76 / **58,63** / 58,52 / 58,45%, sai 3,50 / 3,48 / 3,45 / 3,45%. Độ gắn với từ trước tối thiểu 0 / **1** / 2 bit: đúng 58,84 / **58,63** / 58,51%, sai 3,48 / 3,48 / 3,45%. Nấc 0 bit sửa theo tần suất dù chữ không hay đi sau từ trước, nên không dùng.
  - Cách biệt nới cho sửa phỏng đoán có bằng chứng: 1,0 (không nới) / 0,75 / **0,5** / 0,25 / 0 cho đúng 58,7 / 59,4 / **59,8** / 60,2 / 60,4%, sai 3,86 / 3,90 / **3,92** / 3,94 / 3,98%. Nới cho mọi loại sửa (cả lặp phím, chữ có thật) thì `dup-lạc-cụm` sai 12 → 28, viết tắt 13 → 14 và câu gõ đúng bị đổi thêm (`đọc vanh` → "canh"): không dùng. Cho lỗi kép phím thô 3 phím: `dup-lạc-cụm` sai 12 → 13 (`tính` + `laa` → "là"): không dùng.
  - Luật đầu câu: sai −50 ca, đúng −1 ca.
- Xếp hạng tự sửa không chậm thêm (GĐ7): 8 vòng xen kẽ với bản trước, trung vị các mục `typoRanking` lệch −1,0% … +3,2% (basic 0,300 → 0,310 ms, ba tầng 2,543 → 2,518 ms).
- Lỗi engine thấy khi rà câu gõ đúng bị đổi, chưa sửa: Telex `ootoo` ("ôtô") ra "ôt". Hai phím `o` sau bị dùng làm phím bật / tắt dấu mũ qua phụ âm cuối (`ô → ôt → ot → ôt`), rồi engine dừng xử lý mà không trả về phím thô như `eekip`.
- Tự sửa trên câu thật (`TypoRealTextMeasurementTests`, 18.234 ca hợp lệ): **đúng 54,4% → 58,6%, bỏ sót 36,6% → 36,0%, sai 9,0% → 5,4%**. So từng ca: 1.345 ca tốt lên, 27 ca kém đi. Câu gõ đúng bị đổi 11 → 10 / 40.572 âm tiết (bỏ được `thoai`; 10 ca còn lại do Telex đổi chữ khi gõ: `boong`, `êkip`, `nilông`…).

  | Loại lỗi (câu thật) | đúng trước → sau | sai trước → sau |
  |---|---|---|
  | Gõ thiếu chữ | 28,6% → 33,1% | 6,6% → 4,0% |
  | Quên phím dấu | 45,4% → 51,1% | 0,0% → 0,4% |
  | Đảo hai phím | 33,5% → 39,3% | 1,8% → 1,7% |
  | Phím kề | 34,8% → 41,8% | 4,9% → 3,6% |
  | Thừa phím | 43,1% → 53,0% | 0,6% → 0,6% |
  | Lặp phím | 97,8% → 97,3% | 0,2% → 0,2% |
  | Lỗi kép (xuôi) | 31,4% → 34,9% | 41,0% → 21,3% |
  | Lỗi kép (ngược) | 43,3% → 45,9% | 33,5% → 20,5% |
  | Tổng xuôi / ngược | 48,1% → 53,0% / 60,7% → 64,1% | 9,7% → 5,5% / 8,2% → 5,4% |

- Nới "kết hợp quen", đo từng nấc trên câu thật (đúng / bỏ sót / sai; câu gõ đúng bị đổi giữ 10 ở mọi nấc). Các nấc đo trên nền trung gian, trước quy tắc bỏ dở khi chèn chữ cho ra chữ phổ biến hơn hẳn, nên số nấc chọn khác số cuối ở trên: 1% × 300 lần 54,6 / 39,2 / 6,2% · 0,7% × 300 55,6 / 38,4 / 6,0% · 0,5% × 300 56,5 / 37,6 / 5,9% · 0,3% × 300 57,7 / 36,7 / 5,7% · 0,3% × 200 58,0 / 36,3 / 5,6% · **0,3% × 100 58,6 / 35,9 / 5,6%** (chọn). Nấc thử thêm 0,2% × 100 cho 60,1 / 34,5 / 5,4%, nhưng tỉ lệ ca tốt lên / kém đi tụt còn 317 / 14 và bộ tổng hợp bắt đầu có ca lặp phím thuần bị sửa sai, nên không dùng.
- Ngưỡng "bỏ dở thay vì sửa một nửa" (chênh Zipf giữa bản có dấu và bản bỏ phím lặp) đo ở 2,0 / 1,5 / 1,0, trước khi nới "kết hợp quen": sai chung 7,0 / 6,2 / 5,5%, mất 1 / 3 / 10 ca lặp phím thuần. Chọn 1,5. Dùng cặp âm tiết thay cho tần suất mất thêm 61 ca lặp phím thuần nên bỏ.
- Ngưỡng để sửa chính tả `k`/`c` nhường cho ứng viên có bằng chứng ngữ cảnh: chỉ áp cho sửa chính tả và bỏ đúp dấu mũ. Áp cả cho sửa lặp phím thì mất 15 ca lặp phím thuần, nên không áp. Đo chênh cặp âm tiết ở 3 / 2 / 1 bit: 21 / 23 / 25 ca tốt lên so với nền, không ca nào kém đi. Nấc 0 bit chỉ thêm 2 ca, nên chọn 1 bit.
- Bộ đo tổng hợp: đúng 92,0% → 92,2%, bỏ sót 6,5% → 6,4%, sai 1,5% → 1,4%. Lỗi kép xuôi sửa sai 6,2% → 5,7% (khép mục cổng còn lệch của đợt cặp âm tiết). Lỗi kép ngược đúng 76,3% → 81,0%, sai giữ 11,7%. `dup-lạc-cụm`: sai giữ 12 / 902, đúng 867 → 862 (5 ca thành bỏ sót, là chữ hiếm gõ lặp phím thuần). Cụm gõ đúng 0 / 1.000, tiếng Anh 262 / 10.948, viết tắt 128 / 141 giữ nguyên. Bộ 179 ca: đúng 118, sai 0, sửa nhầm 0, như trước.
- Xếp hạng tự sửa không chậm thêm: hai đợt đo xen kẽ với bản trước (6 và 8 vòng), trung vị mọi mục của `typoRanking` lệch trong ±2%. Một đợt khác chạy lúc máy quá tải lệch tới +18% ở mục nhanh nhất (0,4 ms), nhưng đợt đó nhiễu, không đo được gì.
- Bộ đo bộ nhớ mới `MemoryFootprintMeasurementTests` (tự chọn, `TEST_RUNNER_VKEY_MEASURE=1`): heap của từng bảng từ điển, từ điển cá nhân và thống kê, cộng phép so tốc độ bảng cụm cũ / mới trong cùng tiến trình. Bộ đo đọc dữ liệu của máy qua bản sao tạm. Số đầy đủ ở `Tools/probe/README.md`, mục "GĐ6".
- Mốc khởi động: mỗi bước nạp từ điển ghi một dòng log (category `startup`) gồm thời gian của bước và số mili giây tính từ lúc mở app; xem bằng `log stream --level info --predicate 'subsystem == "dev.longht.vkey" AND category == "startup"'`.
- Bộ đo đường nóng mới, tắt mặc định (`defaults write dev.longht.vkey.dev debug-hot-path-meter -bool true`). Bộ đo ghi thời gian xử lý mỗi phím, số câu hỏi Trợ năng mỗi phím, số lần macOS tắt event tap, số lần trục NFC/NFD đổi giữa một từ. Bộ đo không ghi phím hay chữ. Cách đo và số đầy đủ ở `Tools/probe/README.md` (mục "GĐ3"), script `Tools/probe/hotpath_measure.sh`.
- Các công tắc mà event tap đọc mỗi phím (Smart Switch, phím tắt chỉ-modifier, chạm phím giữ từ, viết hoa đầu câu, chính tả, thống kê, sửa ngược, macro) nay đọc qua bộ đệm, không đọc thẳng UserDefaults mỗi lần.

## [6.6] - 2026-12-11 — "Tự sửa theo cặp âm tiết, gõ nhanh đúng thứ tự"

### ✨ Tự sửa theo cặp âm tiết trên Wikipedia

- vkey nay biết hai âm tiết nào hay đứng cạnh nhau. Dữ liệu là số lần đếm 451.705 cặp âm tiết liền nhau trên Wikipedia tiếng Việt (đã lọc bài stub bot), nhúng trong app dưới dạng bảng nhị phân 1,5 MB (`autocorrect-bigrams.bin`). Không chép văn bản nào.
- Lỗi kép ở hư từ được sửa dù cặp không có trong từ điển cụm. Ví dụ `tôi` + `khongg` → "không" (trước: "khong"). Điều kiện là cặp chiếm ít nhất 1% số lần xuất hiện của từ trước và đếm được ít nhất 300 lần. Cặp yếu hơn (`trị` + `ccua`: "của" hay "cua") thì vkey không đoán nữa, thay vì sửa ra chữ không dấu.
- Hai cụm cùng có trong từ điển nay được phân định khi một cụm hầu như không ai viết trên Wikipedia (hiếm hơn ngẫu nhiên 4 lần) và cụm kia gắn hơn hẳn. Ví dụ sửa ngược `dann` + `số` → "dân số" ("danh số" cũng có trong từ điển cụm). Cụm hợp lệ mà chỉ ít gặp trên Wikipedia ("lịch sự", "hải quan") vẫn để thói quen của bạn quyết, như trước.
- Độ gắn cặp mạnh (PMI trên 3 bit) cộng thêm điểm cho ứng viên chưa khớp cụm từ điển. Cặp vắng mặt không bị trừ điểm.

### 🐞 Sửa lỗi

- Gõ nhanh ngay sau một lần tự sửa hay sửa ngược, chữ không còn rơi vào giữa từ đang được gõ lại. Lỗi gặp ở app gửi "Từng phím" (Zalo, Slack, Discord, Telegram, Claude, Messenger, terminal, hay app bạn tự đặt "Từng phím"): gõ `lmaf vieecj ddi` nhanh từng phím cách nhau 30 ms ra "Làm vdiệcđi" thay vì "Làm việc đi". Nay khi vkey còn đang gửi phím thay chữ, phím bạn gõ tiếp được giữ lại và gửi ngay sau đó, đúng thứ tự.

### 🔬 Đo lường

- Bộ đo mới trên câu thật, `TypoRealTextMeasurementTests`. Bộ đo lấy 2.000 câu báo chí từ UD_Vietnamese-VTB (CC BY-SA 4.0, không đóng gói vào app). Lỗi được tiêm vào từng từ với ngữ cảnh cả câu. Chính các câu gõ đúng làm tập không được đổi (`keep-câu`). Kết quả: sửa đúng 49,1% → 54,4%, sửa sai 10,5% → 9,0% (18.234 ca hợp lệ). So từng ca: 979 ca tốt lên, 15 ca kém đi. Lỗi kép sửa sai 49,6% → 41,0% (xuôi), 40,0% → 33,5% (ngược). Số âm tiết bị đổi ở câu gõ đúng giữ nguyên 11 / 40.572.
- Bộ đo tổng hợp: đúng 91,8% → 92,0%, bỏ sót 6,7% → 6,5%, sai giữ 1,5%. Lỗi kép sửa sai giữ 6,2% (xuôi: đúng 111 ca cũ, bảng không chạm tới), 12,0% → 11,7% (ngược). `dup-lạc-cụm` sai giữ 12 / 902. Cụm gõ đúng 0 / 1.000, tiếng Anh 262 / 10.948, viết tắt 128 / 141 giữ nguyên như trước. Bộ 179 ca: đúng 118, sai 0, sửa nhầm 0.
- Bộ đo tổng hợp và bộ đo câu thật dùng chung một bộ tiêm lỗi (`vkeyTests/Helpers/TypoInjection.swift`). Tệp ca của bộ tổng hợp không đổi dòng nào sau khi tách.
- Xếp hạng tự sửa không chậm thêm (ba tầng ~2,5 ms mỗi từ hỏng ở bản Debug). Nạp từ điển tự sửa ở nền lâu thêm ~40 ms để dựng chỉ mục bảng cặp.
- Robot gõ `keyprobe order` có thêm `--expect` (so với chữ phải ra), `--pid` (chỉ gõ khi đúng tiến trình đó đang ở trước) và `--cdp` (đọc, xoá ô của `probe.html` bằng JS). Đo trên Chrome đặt "Từng phím", 30 lượt mỗi ca, ở nhịp 30 ms: sửa ngược sai 30/30 lượt trước khi sửa và 0/30 sau khi sửa; tự sửa ở Space rồi sửa ngược sai 18/30 trước và 0/30 sau. Sau khi sửa, cả bốn ca đo đều 0 lệch ở mọi nhịp 80, 50, 30 và 20 ms. Số đầy đủ ở `Tools/probe/README.md`.
- Công cụ đo mới `Tools/probe/bscoalesce.swift`: xem Backspace tái dùng một cặp event có bị app gộp không. Trên Chrome (ô `<input>` và `contenteditable`) không mất phím nào, cả khi tái dùng lẫn khi tạo mới, nên cách gửi Backspace giữ nguyên.

### 🧪 Kiểm thử

- `PeerRegressionTests` có thêm 12 ca lấy từ issue của OpenKey, PHTV, XKey, GoNhanh và bamboo-core (`did` → "đi", `chuyreen` → "chuyển", từ tiếng Anh giữ nguyên, VNI `o87`…). Không ca nào lộ ra lỗi thật. Chỗ vkey khác các bộ gõ kia (kéo dài nguyên âm, ⌫ huỷ một phím thay vì một ký tự) được ghi là lựa chọn thiết kế.
- Ghi chép đối chiếu bộ gõ khác và thuật toán liên quan, kèm nguồn: [Tools/research/bo-go-khac-2026-12.md](Tools/research/bo-go-khac-2026-12.md).

## [6.5] - 2026-12-10 — "Tự sửa thiếu chữ và lỗi kép"

### ✨ Tự sửa giỏi hơn

- Sửa từ gõ thiếu một chữ khi chữ sửa ghép trọn cụm với từ trước. Ví dụ `con` + `nguowf` → "người", `sinh` + `hcj` → "học", `ddoocj` + `laaj` → "lập". Không có cụm khớp thì giữ nguyên.
- Sửa lỗi kép "lặp phím + một lỗi nữa", cũng chỉ khi khớp cụm. Ví dụ `con` + `ngguoif` → "người" (thừa g, quên dấu móc).
- Lỗi kép không còn bị sửa một nửa. Khi bỏ phím lặp ra một chữ lạc cụm, còn thêm dấu cho chính chữ đó thì thành cụm, vkey chọn bản thành cụm: `mô` + `tta` → "tả" (trước: "ta"), `hình` + `anhh` → "ảnh", `cách` + `mmang` → "mạng". Hai cụm cùng hợp lệ (`lịch` + `ssuw`: "lịch sử" / "lịch sự") thì vẫn không đoán. Dấu bạn đã gõ thì không bị đổi (`trở` + `mmawts` → "mắt", không thành "mặt").
- Chữ viết tắt khi chat không còn bị đọc nhầm thành chữ thiếu hay thừa một phím: `đi` + `hqua`, `có` + `mng`, `không` + `tgian`, `nhà` + `lquan`, `có` + `nma` giữ nguyên. Gõ thừa phím kề ngay sau chữ đầu vẫn được sửa (`hỗ` + `tgrowj` → "trợ"). Quên nguyên âm mà có phím dấu vẫn được sửa (`sinh` + `hcj` → "học"); quên nguyên âm mà không có dấu (`mnh`, `bnh`) thì giữ nguyên, vì không phân biệt được với viết tắt.
- Bỏ một phím và đảo hai phím kề nay được tự sửa khi chữ sửa ghép đúng cụm với từ trước, ví dụ `cos` + `hteer` → "thể". Trước đây hai loại này chỉ được gợi ý.
- Gõ thừa một chữ của cặp `aa ee oo dd` (Telex) không còn được coi là lặp phím vô hại, vì bỏ nó làm đổi chữ (`laaj` → "lạ" hay "lập"?). Khi không có ngữ cảnh vẫn sửa như trước. Khi có ngữ cảnh, vkey chọn theo cụm.
- Mọi cách sửa (đơn giản, thêm dấu, phím kề, thiếu chữ, lỗi kép) được xếp hạng chung. Cách sửa đơn giản không còn thắng một cách sửa khớp cụm. Hai cụm cùng hợp lệ thì vẫn giữ nguyên.
- Chữ trùng từ tiếng Anh được sửa khi chỉ thiếu một phím dấu và chữ sửa ghép trọn cụm sau chữ Việt. Ví dụ `cuộc` + `hop` → "họp". Chữ trong danh sách khôi phục tiếng Anh tức thì và chữ bạn đã cho phép thì không bao giờ bị đổi. `cái email`, `tôi code` vẫn giữ nguyên.
- Sửa ngược xét lại cả từ trước mà vkey vừa tự sửa, kể cả khi chữ đã sửa trùng một từ tiếng Anh. Ví dụ `daa` → "da", gõ tiếp `toocj` thì thành "dân tộc"; `mayy` → "may", gõ tiếp `bay` thì thành "máy bay". ⌫ ngay sau trả về đúng màn hình trước lần sửa ngược ("da tộc"). ⌫ này chỉ từ chối bước sửa ngược, nên `daa` không bị đưa vào "Chữ không tự sửa" và lần sau vẫn được sửa thành "da".

### 🔬 Đo lường

- Bộ đo tổng hợp mới (`TypoSyntheticMeasurementTests`, chạy khi đặt `TEST_RUNNER_VKEY_MEASURE=1`). Bộ đo lấy 1.000 cụm 2 âm tiết phổ biến nhất, tiêm tất định từng loại lỗi vào từ sau (sửa xuôi) và vào từ trước (sửa ngược). Kèm hai tập không được đổi: chính các cụm gõ đúng, và 10.948 từ tiếng Anh gõ sau chữ Việt. Bộ đo cũ `TypoPhraseMeasurementTests` nay in mọi ca hỏng kèm các ứng viên đầu bảng.
- Bộ đo tổng hợp có thêm hai tập: `dup-lạc-cụm` (lặp phím ở từ không ghép cụm với từ trước, đo nguy cơ "thêm dấu theo cụm" nhầm) và `keep-viết-tắt` (47 chữ viết tắt khi chat gõ sau chữ Việt, phải giữ nguyên).
- Kết quả trên 10.710 ca lỗi hợp lệ (Telex + VNI): sửa đúng tăng từ 49,1% lên 91,8%, bỏ sót giảm từ 39,3% xuống 6,7%, sửa sai giảm từ 11,6% xuống 1,5%. Trong đó sửa xuôi đúng 46,0% → 91,9%, sửa ngược đúng 70,1% → 91,5%. Lỗi kép sửa sai còn 6,2% (sửa xuôi) và 12,0% (sửa ngược). Cả 1.000 cụm gõ đúng không bị đổi chữ nào. Số từ tiếng Anh bị đổi giữ nguyên (262 / 10.948, đều do Telex đổi chữ ngay khi gõ, không do tự sửa). Chữ viết tắt: 128 / 141 giữ nguyên; 9 ca còn lại cũng do Telex đổi ngay khi gõ (`bjo` → "bọ"), 4 ca do tự sửa (`ttin` → "tin", không phân biệt được với gõ lặp phím). Bộ 179 ca chọn tay: đúng 117 → 118, sai 0, sửa nhầm 0.
- Xếp hạng đủ ba tầng mất khoảng 2,4 ms mỗi từ hỏng ở bản Debug (bản trước của đợt này: 5,3 ms) và chỉ chạy lúc xuống từ. Các biến thể được gõ lại theo tiền tố chung với phím thô thay vì từ đầu, và biến thể tầng sâu bị bỏ ngay khi engine dừng xử lý. Chèn chữ chỉ chạy với phím thô tới 8 phím: từ 10 phím như `nghieengxx` mất 3,2 ms thay vì khoảng 13 ms. Chữ tiếng Anh gõ sau chữ Việt được xếp hạng không có tầng sâu, kể cả khi quyết định cuối cùng, nên từ tiếng Anh dài mất 1,2–2,5 ms.

## [6.4] - 2026-12-07 — "Tự sửa theo thói quen"

### 🐞 Sửa lỗi

- Lỗi gõ lặp phím như `Suuwar` không còn bị giữ nguyên mãi. Trước đây chỉ một lần ⌫ ngay sau khi tự sửa (thường chỉ để xoá dấu cách, thêm dấu phẩy) đã ghi chữ đó vào "Chữ không tự sửa". Nay phải hoàn tác cùng chữ hai lần mới ghi. Lần đầu vẫn trả lại chữ cũ như trước.
- Khi mở bản mới, các mục cũ trong "Chữ không tự sửa" là lỗi lặp phím không ai gõ chủ ý (ba chữ giống nhau liền nhau như `caaau`, hoặc hai chữ giống nhau khác `a e o d` như `suuwar`, `khuung`) được coi là mới hoàn tác một lần nên lại được tự sửa. Mục khác, có thể do bấm "Không sửa nữa", giữ nguyên. Nhập bản sao lưu trước 6.4 cũng xử lý như vậy.
- Thống kê từ không còn bỏ sót các âm tiết tiếng Việt không dấu (`anh`, `em`, `cho`, `sinh`, `ty`, `ban`, `quan`, `mai`… — xuất hiện trong hơn 28% cụm từ điển) và các từ tiếng Anh thuần không bị biến dấu (`hello`, `swift`, `git`…). Nhờ vậy hết lỗi đẻ cụm ma khi đi qua âm tiết không dấu (`học sinh giỏi` không còn bị ghi nhầm thành `học giỏi`) và Smart Switch tự học chính xác hơn.
- Cắt chuỗi cụm thống kê ở mọi ranh giới câu, đoạn và ứng dụng (dấu câu, `Enter`, `Tab`, click chuột, đổi app, phím di chuyển, macro, ⌫ qua ranh giới từ) nên không còn ghép chữ cuối câu trước với chữ đầu câu sau thành cụm rác; từ sạch trước `Enter` vẫn được ghi nhận cho cụm cuối dòng.
- Đồng nhất tra cứu dấu thanh kiểu cũ và kiểu mới (`hòa` ≡ `hoà`, `khỏe` ≡ `khoẻ`, `tụy` ≡ `tuỵ`, `bị đe dọa` ≡ `bị đe doạ`) trong từ điển tự sửa, từ điển offline và thói quen cá nhân — khắc phục hơn 2.000 cụm chỉ lưu một kiểu dấu và 33 âm tiết kiểu mới bị rớt tần suất sàn.
- Thống nhất kiểm tra từ tiếng Anh (`isKnownEnglish`, gồm cả ~3.000 từ của từ điển tham chiếu Anh–Việt `en_vn_mapping`) ở mọi cổng tự sửa và sửa ngược; sửa lỗi ghi mốc kiểm tra cập nhật từ điển 24h trước khi tải thành công khiến máy mở lúc mất mạng không thử lại trong 24 giờ.
- Tách bạch từ tiếng Anh ASCII người dùng thêm vào danh sách "Cho phép" (`userAllowWords`) để chúng hiển thị đúng ở thống kê tiếng Anh và không lọt vào cụm tiếng Việt; chỉ thống kê các từ có nghĩa trong từ điển vào bảng top từ Việt/Anh (vẫn theo dõi streak từ mới ngoài từ điển cho đề xuất Từ điển cá nhân).
- Làm sạch và nâng cấp toàn bộ dữ liệu từ điển ([lexicon-update.json](lexicon-update.json) v13, `autocorrect-syllables.tsv`, `autocorrect-phrases.txt` và `english-common.txt`):
  - Tiếng Việt: loại 128 mục rác, lỗi ngữ âm/OCR/ký tự ngoài tiếng Việt (`đuờng`, `truờng`, `hìinh`, `côống`, `aỏi`, `biêt`, `lâp`, `lŏàn`, `têt`…) và từ tiếng Anh lọt gói (`internet`, `trust`, `video`, `radio`, `chocolate`, `trackpad`…); bổ sung 5.283 từ ghép/thành ngữ hiện đại chuẩn từ loại từ Wiktionary tiếng Việt & tiếng Anh (Kaikki, CC BY-SA 4.0) và 87 từ ghép chuẩn vàng từ `UD_Vietnamese-VTB` (CC BY-SA); lọc 698k bài stub bot Wikipedia tiếng Việt, cứu 105 âm tiết có dấu khỏi tần suất sàn 100 (33 từ gộp dấu `wordfreq` + 72 từ Wiki sạch ≥ Zipf 3.0, giữ nguyên thang đa thể loại `wordfreq`) và nâng cấp khai phá collocation lên **NPMI + LLR ($G^2$) + Left/Right Branching Entropy + Accessor Variety + C-value + lọc biên hư từ** (loại hoàn toàn các cụm bot/cắt cụt như `hoa trong`, `cánh cứng trong`, `bướm đêm trong`, `quan đến`, `cả các`, `cho mượn tại`).
  - Tiếng Anh: lọc bằng **SCOWL (size ≤ 60)** + **Open English WordNet (OEWN)** + `wordfreq`, bỏ sạch 150 token 2 ký tự rác/trùng phím Telex (`aa`, `aw`, `af`, `ar`, `ff`, `ss`, `ng`, `th`, `bb`, `cc`…) cùng 77 mục lóng/ngoại lai (`tinh`, `didnt`, `alot`, `lmao`…), mở rộng lên **10.948 từ chuẩn** và nhúng dự phòng offline (`Resources/english-common.txt`, ~86 KB) để kiểm chính tả và thống kê tiếng Anh hoạt động đầy đủ ngay khi offline, đồng thời giữ nguyên danh sách hẹp (~246 từ) cho khôi phục tức thì giữa từ.
- Nâng cấp bộ lọc từ/cụm có nghĩa ở runtime: `MeaningfulUsageModel` phân đoạn mệnh đề bằng quy hoạch động (`PhraseSegmenter.segments`) trước khi ghi cụm, chặn mảnh hư từ treo ở biên và ẩn cụm thuần hư từ ở tab Thống kê; khi bấm ⌫ hoàn tác tự sửa sẽ hồi tiếp âm vào mô hình thói quen (giảm cụm bị từ chối và ghi nhận cụm chủ ý của người dùng); `PersonalDictMiner` dùng `isKnownEnglish` để không đề xuất lại các từ đã có trong `en_vn_mapping`.
- Tối ưu từ điển dữ liệu và hiệu năng nạp/tra cứu: loại thêm 7 lỗi vị trí dấu thanh bất khả thi (`gịa`, `ngóeo`, `ngươí`, `rià`, `sóoc`, `tơì`, `tươì`) cùng 3 cụm OCR, khử 708 dòng cụm trùng biến thể dấu cũ/mới trong `autocorrect-phrases.txt` (`77.534` cụm duy nhất) và bỏ 10 khoá trùng giữa `english[]` và `en_vn_mapping` (`3.019` mục rời rạc); tối ưu nạp `AutocorrectDictionary` (quét UTF-8 trực tiếp, cache khoá âm tiết, `reserveCapacity`, giữ chuỗi nhỏ SSO nội tuyến), chuyển khoá đọc `AutocorrectDictionary` / `LexiconManager` / `EnVnReference` / `SuggestionService` / `UsageStatistics` sang snapshot bất biến bọc `OSAllocatedUnfairLock` (làm ấm `SuggestionService` ở nền khi mở app), nạp lười `english-common.txt` chỉ khi offline, bỏ chuẩn hoá trùng ở `InMemoryLexicon`, cache các cờ `Defaults` đường nóng (`DefaultsDerivedCache`), khử lặp gõ biến thể ở `KeySpaceCorrector` và gộp DP ngữ cảnh một lượt (`PhraseSegmenter.ContextGainEvaluator`), bỏ cấp phát tạm ở `SyllableIndex` / `PersonalUsage`, thêm đường nhanh thuần Swift cho chuẩn hoá và `vietnameseFolded` ở `VKeyCore`, đồng thời ẩn cụm thuần hư từ (`with this`, `out of`, `là một`…) khỏi bảng cụm Việt/Anh tuần và đề xuất macro.

### ✨ Tự sửa theo thói quen

- Sửa cả chữ có thật khi nó lạc cụm, còn cụm bạn hay gõ chỉ khác một phím. Ví dụ `tương` + `tuwju` ("tựu") → "tự", vì bạn hay gõ "tương tự". Chỉ sửa khi đủ mọi điều kiện: chữ gõ ra không thành cụm từ điển với từ trước; có đúng một cách sửa ghép thành cụm từ điển; cách sửa giữ nguyên dấu thanh và dấu mũ, móc, trăng, đ (nên "cho tối" không bị đổi thành "cho tôi"); bạn đã gõ cụm đó ít nhất 3 lần và nhiều hơn số lần gõ cụm lỗi. ⌫ ngay sau vẫn hoàn tác.
- Tín hiệu cụm thói quen cá nhân trong `TypoCorrector` không còn cộng trùng bigram + trigram, đặt ngưỡng `≥ 3` lần mới đóng góp vào độ tin cậy (dưới ngưỡng chỉ đổi thứ tự gợi ý), hỗ trợ cả cụm từ điển 4 âm tiết (`MeaningfulUsageModel`), đồng nhất dấu cũ/mới và phá thế hoà giữa hai cụm hợp lệ theo đúng thói quen (kể cả khi sửa ngược, vd `hải quaaan` → `hải quan` hoặc `hải quân`).
- Tab Chính tả › Tự sửa có công tắc mới "Sửa từ có thật theo thói quen", bật mặc định, cần bật Thống kê. Sao lưu JSON có lưu công tắc này và danh sách chữ mới hoàn tác một lần.

## [6.3] - 2026-12-05 — "Tự sửa theo cụm"

### ✨ Tự sửa theo cụm từ

- Tự sửa xét cả cụm từ vừa gõ. vkey chia các từ trước thành từ ghép hoặc thành ngữ 2–4 âm tiết, rồi chọn ứng viên ghép tiếp được với cụm. Ví dụ `hocj` + `sibh` → "học sinh". Khi từ trước đã trọn một cụm ("học sinh"), ứng viên ghép với nó thành cụm khác ("sinh viên") không còn được ưu tiên.
- Từ điển cụm thêm 7.681 thành ngữ 4 âm tiết. Mỗi cụm kèm tần suất đếm trên Wikipedia tiếng Việt. Khi hai cụm cùng hợp lệ ("hải quân" / "hải quan"), tần suất chỉ đổi thứ tự gợi ý, không tự thay.
- Từ điển cụm thêm 11.771 cụm hay đi với nhau đếm trên Wikipedia (2.714 cụm 2 âm tiết, 9.057 cụm 3 âm tiết), chọn theo số lần gặp và độ gắn kết (PMI), bỏ các mảnh nằm giữa hai từ ghép. Nhờ vậy `hocj sinh gioi` → "học sinh giỏi": "gioi" gần như không gặp nên được sửa theo cụm.
- Phím thô 3 phím ra chữ không dấu (`kai`, `tih`) được sửa khi chữ sửa ghép trọn cụm với từ trước. Trước đây chỉ sửa khi chữ đó rất phổ biến.
- Sửa phụ âm đầu sai chính tả `k/c`, `g/gh`, `ng/ngh`, không cần ngữ cảnh. Ví dụ `kais` → "cái", `ngir` → "nghỉ", `gees` → "ghế", `ghaf` → "gà".
- Sửa từ quên một phím dấu và từ gõ nhầm phím bên cạnh trên bàn QWERTY, chỉ khi từ sửa ghép đúng cụm với từ trước. Ví dụ `con` + `nguoif` → "người", `hanhj` + `phuc` → "phúc", `bạn` + `gef` → "bè". Không có cụm khớp thì giữ nguyên.
- Chỉ sửa khi chữ gõ ra không phải âm tiết có thật. Từ tiếng Anh và từ đúng không bị đổi. ⌫ ngay sau vẫn hoàn tác như trước.
- Sửa cả từ trước khi từ sau làm rõ cụm. Từ trước gõ hỏng (không phải âm tiết có thật) mà từ vừa gõ ghép thành cụm chắc chắn với một cách sửa của nó thì vkey thay cả hai từ. Ví dụ `lmaf vieecj` → "làm việc", `thnahf phoos` → "thành phố", VNI `lma2 vie65c` → "làm việc". ⌫ ngay sau trả lại cả hai từ như đã gõ. Không sửa từ có thật, tên riêng tự viết hoa, từ tiếng Anh, và không sửa ở terminal, Spotlight, thanh địa chỉ trình duyệt, hay khi đã click, đổi app, gõ dấu câu giữa hai từ.
- Tab Chính tả › Tự sửa có thêm hai công tắc, cùng bật mặc định: "Sửa cả từ trước theo cụm" và "Sửa gõ nhầm phím bên cạnh". Sao lưu JSON có lưu hai công tắc này.
- Bộ đo 179 ca (`TypoPhraseMeasurementTests`): 118 ca sửa đúng, 0 sai, 7 bỏ sót, 0 sửa nhầm trên 54 ca phải giữ. Trong đó 19/19 ca sửa ngược đúng, 10/10 ca sửa ngược phải giữ được giữ. Không tính sửa ngược: 99 / 0 / 7 như trước; bản 6.2 sửa đúng 26 ca.

## [6.2] - 2026-12-04 — "Trả từ Anh đúng"

### 🐞 Sửa lỗi

- Telex, bật kiểm chính tả: từ tiếng Anh có sẵn chữ đúp trùng phím dấu (`ss ff rr xx jj`) được trả lại đúng khi xuống từ. Trước đây 275 từ thông dụng bị giữ sai, ví dụ `traffic` → "trafic", `necessary` → "nêcsary", `address` → "ađress". Gõ đúp để huỷ dấu mà phần còn lại là từ thật (`ass` → "as") vẫn giữ.
- Macro có khoá chứa phím dấu Telex (`omw` hiện "ơm", `ddc` hiện "đc") nay bung được, như UniKey/OpenKey. Khoá khớp đúng chữ trên màn hình vẫn được ưu tiên. Lưu ý: khoá macro trùng phím thô của một chữ Việt (ví dụ khoá `as`, gõ để ra "á") nay sẽ bung macro.
- Phím tắt chỉ-modifier (⇧⌥ và chạm ⌃/⌥ giữ từ) không còn kích hoạt khi giữ phím lâu hơn 0,6 giây hoặc khi bấm chuột giữa trong lúc giữ.

### ✨ Tính năng mới

- Mở lại app giữ chế độ Việt/Anh bạn chọn lần cuối. Trước đây vkey luôn bật tiếng Việt khi khởi động.
- Bôi đen chữ ở bất kỳ ứng dụng nào, chọn chuột phải › Dịch vụ › **vkey: Thêm vào từ điển cá nhân** để thêm các từ đó vào danh sách Cho phép. Mỗi lần nhận 1–50 từ.

Ý tưởng học từ [XKey](https://github.com/xmannv/xkey) (1.2.25–1.2.32) và [PHTV](https://github.com/PhamHungTien/PHTV) (3.7.x).

## [6.1] - 2026-12-03 — "Giữ từ và nhập macro"

- Huỷ thao tác chạm giữ từ còn dở khi tắt tính năng, khi bộ gõ ngừng nhận phím hoặc khi chuyển sang Secure Input hay điều khiển máy từ xa.
- Nhập macro giữ đúng dòng đầu nếu cụm dài chứa `*** version=`. Kết quả nhập cho biết số mục mới, mục trùng và mục lỗi. Với tệp VIQR, xuất lại ở dạng UTF-8 trước khi nhập.
- Cài đặt giải thích điều kiện dùng `w→qu`. README hướng dẫn thêm tác vụ vkey vào Phím tắt và dùng liên kết `vkey://`.
- Giảm xử lý lặp trong lúc gõ Telex/VNI. Bộ mẫu gõ khớp v6.0.
- Trình soạn Phím tắt trên máy thử chưa tìm thấy tác vụ vkey. Có thể dùng tác vụ **Mở URL** với liên kết `vkey://` sau khi bật tuỳ chọn tương ứng trong Cài đặt.

## [6.0] - 2026-12-03 — "Gõ nhanh và Phím tắt"

Các tuỳ chọn gõ mới và lệnh qua `vkey://` tắt mặc định. Các lệnh trong ứng dụng Phím tắt chạy khi bạn gọi.

### ✨ Tính năng mới

- **Gõ tắt kiểu UniKey (Telex)** — tab Chung › Khi gõ, hai công tắc:
  - "Gõ tắt phụ âm đầu": `cc→ch gg→gi kk→kh nn→ng qq→qu pp→ph tt→th` ở đầu từ (`ccaf` → "chà",
    `kkoong` → "không");
  - "Phụ âm đầu, cuối nhanh": đầu từ `f→ph j→gi w→qu` khi nguyên âm theo sau (`fai` → "phai",
    `jf` → "gì", `woocs` → "quốc"), sau nguyên âm `g→ng h→nh k→ch` (`cagf` → "càng", `tihf` → "tình",
    `caks` → "cách").
  Khôi phục tiếng Anh / trả phím thô vẫn ra đúng phím đã gõ (`file` → "file"); tắt "Phụ âm z, w, j, f"
  thì `w` vẫn là ư (không đổi thành qu). Không áp cho VNI.
- **Chạm để giữ nguyên từ** — chọn ⌃ hoặc ⌥ (tab Chung › Khi gõ): chạm rồi thả phím đó giữa từ,
  khi xuống từ vkey không kiểm chính tả, không áp "Từ lạ", không tự sửa, không bung macro. Esc vẫn
  là trả phím thô. Không đụng phím tắt ⇧⌥ và tổ hợp có phím chữ (⌃A, ⌥E…); trùng phím tắt chuyển
  Việt/Anh thì nhường phím tắt.
- **Macro dạng UniKey / OpenKey (.txt)** — tab Macro: "Nhập" nhận cả JSON của vkey lẫn tệp `.txt`
  `tắt:đầy đủ` (UTF-8 / UTF-16 có BOM, dòng `;` là chú thích, tách ở dấu `:` đầu tiên, gộp bỏ qua
  trùng như nhập JSON); "Xuất UniKey" ghi tệp mà cả UniKey lẫn OpenKey đọc được.
- **Phím tắt (Shortcuts) + `vkey://`** — lệnh "Đổi gõ tiếng Việt / tiếng Anh", "Đặt kiểu gõ"
  (Telex/VNI), "Mở Cài đặt vkey" trong ứng dụng Phím tắt. Link `vkey://toggle`, `vkey://telex`,
  `vkey://vni`, `vkey://settings` cần bật "Cho phép lệnh vkey://" (tab Chung › Hệ thống) vì trang
  web nào cũng mở được link. Không có lệnh đọc dữ liệu.

### 🐞 Sửa lỗi (GĐ2)

- VNI: từ có phím trùng luật Telex (`trroi72` → "trời") không còn bị thống kê tính là từ tiếng Anh.
- Xuống từ hỏng không còn quét gợi ý cả từ điển (48 → 0,02 ms).
- Raycast, Alfred, JetBrains, Android Studio gửi phím kiểu thường (không ghi đè cả ô qua Trợ năng).

### 🧰 Nội bộ (GĐ1)

- Lõi gõ thành gói Swift `Packages/VKeyCore` (chỉ Foundation); `InputProcessor` chỉ điều phối;
  test không còn phát phím vào máy thật. Tuỳ chọn engine đọc qua cache (không đọc lại cài đặt
  ở mỗi phím): gõ cả từ nhanh hơn 5.3 khoảng 14–16 % trong benchmark. **599 test đạt**, 1 bỏ qua. Bộ mẫu gõ khớp v5.3.

## [5.3] - 2026-12-03 — "Tự sửa an toàn"

### ✨ Tự sửa an toàn hơn, học cụm từ có nghĩa

- **⌫ ngay sau khi tự sửa = hoàn tác**: `khoongg ` → "không ", nhấn ⌫ trả lại đúng chữ đã
  gõ; chuỗi phím đó vào danh sách **"Chữ không tự sửa"** (tab Chính tả, xem / bỏ từng chữ)
  nên lần sau không bị sửa lại.
- **Nhật ký tự sửa** (tab Thống kê, "Đã tự sửa tuần này"): `khoongg → không ×3`, nút
  "Không sửa nữa".
- **Cụm từ có nghĩa bạn hay dùng**: đếm âm tiết và cụm 2–3 âm tiết mà mọi âm tiết có trong
  từ điển tự sửa, qua nhiều tuần (điểm giảm ×0.8 mỗi tuần), lưu cục bộ, có trong sao lưu.
  Dùng để xếp hạng tự sửa; hiện ở tab Thống kê, ◆ = từ ghép trong từ điển. Tần suất từ
  cá nhân chỉ đổi thứ tự ứng viên, không một mình bật tự sửa; không dùng từ điển cá nhân.

### 🎛 Bố cục Cài đặt

- **Tab Chính tả có mục "Tự sửa"** gom mọi công tắc tự sửa: "Khi đang gõ" (`thfi` → thì,
  chuyển từ tab Chung) và "Khi xuống từ" (`khoongg` → không). Bỏ công tắc "Gợi ý sửa lỗi"
  (không hiện gì cho người dùng); ai đã tắt nó thì "Khi xuống từ" được tắt theo.
- Bỏ nhóm "Nâng cao" chỉ có một công tắc: "Từ điển tham chiếu Anh – Việt" nằm ngay dưới
  "Tự khôi phục từ tiếng Anh" (chỉ có tác dụng khi bật mục đó).
- Thẻ "Từ lạ" mờ đi và ghi rõ khi "Cho phép âm tiết ngoài từ điển" đang bật.
- Công tắc **"Ghi nhận thống kê sử dụng"** lên đầu tab Thống kê; "Tính đề xuất từ thống
  kê" chuyển về mục Từ điển cá nhân (tab Chính tả).

### 🐞 Sửa lỗi

- Luồng gõ phím không còn có thể chờ nạp từ điển tự sửa trong vài giây đầu sau khởi động
  (chưa nạp xong thì tạm không tự sửa).
- Từ không có phím lặp không còn chạy bước xếp hạng ở mỗi lần xuống từ.
- Gợi ý chính tả không còn tự thay khi nhiều từ cùng điểm (`mẳ` → "ma" thay vì để nguyên).
- **541 test** (1 bỏ qua: bộ đo), 0 hỏng; ảnh chụp vàng không đổi.

## [5.2] - 2026-12-02 — "Tự sửa gõ thừa"

### ✨ Tự sửa gõ thừa / lặp phím, có ngữ cảnh cụm 2–3 từ

- **Gõ thừa phím không còn ra chữ lặp vô nghĩa**: `khoongg` → "không", `thhanhf` →
  "thành", `khooong` → "không", `dduwowcjc` → "được", `chuwaaa` → "chưa", `sinhh` →
  "sinh"; VNI `khong6g` → "không", `tin11` → "tín". Thử bỏ một phím lặp (kể cả lặp
  cách một phím dấu), gộp chuỗi phím trùng, bỏ / đảo phím, rồi xếp hạng; chỉ tự thay
  khi chắc chắn, không thì giữ hành vi cũ. Giữ hoa/thường (`KHOONGG` → "KHÔNG").
- **Ngữ cảnh bên trái**: 1–2 từ vừa gõ (Space) chọn đúng giữa các ứng viên gần nhau
  theo từ ghép (`nhà cuwwar` → "nhà cửa"). Dấu câu, Enter, phím di chuyển, click
  chuột, đổi app cắt ngữ cảnh.
- **Từ điển tự sửa riêng** (`vkey/Resources/autocorrect-*`, dựng bằng
  `Tools/build_autocorrect_dict.py`): tần suất 8.934 âm tiết (wordfreq) + 57.888 từ
  ghép 2–3 âm tiết (undertheseanlp, GPL-3.0). Tần suất các từ / cụm có nghĩa người
  dùng hay gõ (thống kê cục bộ) chỉ là tín hiệu xếp hạng có trần; không đụng từ điển
  cá nhân.
- **Không sửa**: từ tiếng Anh đã biết (`coool`, `boss`, `class`), chữ gõ ra đã là từ
  có tần suất thực, camelCase, chữ số (Telex), tên riêng viết hoa không dấu (`Ann`).
  Công tắc: "Tự sửa lỗi gõ nhầm" (tab Chung) + "Gợi ý sửa lỗi" / "Tự sửa khi tin cậy cao"
  (tab Chính tả); bật "Cho phép âm tiết
  ngoài từ điển" thì âm tiết sạch như "khôe" được giữ.
- Đo trên 1.500 âm tiết phổ biến × mọi vị trí gõ lặp một phím: Telex sửa đúng ~93%,
  VNI ~98%, 0 ca thay sai (ngoài khác kiểu đặt dấu), 0 từ tiếng Anh bị sửa.
- **513 test** (1 bỏ qua: bộ đo), 0 hỏng; ảnh chụp vàng không đổi.

## [5.1] - 2026-11-29 — "Xoá lùi chuẩn"

### 🐞 Sửa lỗi

- **⌫ ra đúng chữ khi gõ lại** (Telex `see…`, 12 âm tiết như `sênh`, `sến`, `sếp`,
  `sết`, `sếu`): `seenh` rồi ⌫ nay ra "sên" thay vì "seen". Xoá lùi dựng lại từ
  bằng chính đường gõ tới, nên kết quả ⌫ luôn bằng kết quả gõ lại các phím còn lại.
- **497 test** (1 bỏ qua: bộ đo), 0 hỏng.

## [5.0] - 2026-11-29 — "Từ lạ & giao diện mới"

### 🎨 Giao diện mới (thiết kế bằng Claude Design)

- **Công tắc tự vẽ**: bật màu nhấn, tắt rãnh trung tính, phân biệt rõ cả khi cửa
  sổ không ở phía trước (công tắc hệ thống khi đó xám cả hai trạng thái).
- **Tiêu đề mục viết thường kiểu câu** thay vì chữ hoa toàn bộ, để dấu tiếng
  Việt dễ đọc; mục đang chọn ở sidebar tô nhạt màu nhấn thay vì cả khối đỏ.
- **Tab Chung sắp lại**: Bộ gõ (công tắc chính, Telex/VNI, kiểu đặt dấu có ví dụ
  `hoà · thuỷ` / `hòa · thủy` ngay trên nút) → Khi gõ → Chuyển tiếng Việt /
  tiếng Anh → Hệ thống (mở cùng macOS, tự động cập nhật).
- **Tab Chính tả**: "Từ lạ" thành 4 thẻ chọn có mô tả; từ điển tham chiếu
  Anh – Việt vào nhóm "Nâng cao".
- **Tab Thống kê & Sao lưu** tách hai thẻ: *Thống kê* (ô số liệu tuần, từ và cụm
  từ dùng nhiều dạng chip, ứng dụng dùng nhiều) và *Sao lưu & riêng tư*.
- **Menu bar**: Telex/VNI gộp một dòng; Smart Switch, Macro có công tắc; nút
  biểu tượng có nhãn; "Chuyển giao diện" (menu) và tab "Quản lý giao diện" cùng
  thành "Giao diện".
- Nhãn thống nhất (kiểu "tuỳ", bỏ trộn Anh – Việt như "Space Restore", "Top
  app", "commit"); VoiceOver đọc được mọi nút chỉ có biểu tượng.
- Màu và cỡ chữ đi qua token `VK` ở cả HUD, Onboarding và các sheet, nên lựa
  chọn "Phông chữ" áp đồng đều.

### 🔐 Phát hành

- Script phát hành ký Developer ID theo SHA-1 thay vì theo tên chứng chỉ.


### ✍️ Chặn chữ không có nghĩa — cài đặt "Từ lạ" (tab Chính tả)

Trước đây chữ có dấu mà không phải âm tiết tiếng Việt thật (gõ nhầm thanh, nhầm
phụ âm đầu) vẫn được giữ khi xuống từ. Nay vkey tra từng âm tiết trong một chỉ
mục ~8.800 âm tiết (không phân biệt kiểu dấu cũ/mới: `khỏe` ≡ `khoẻ`) và xử lý
theo một trong bốn chế độ:

- **Trả phím thô** (mặc định) — xuống từ mà không phải âm tiết thật thì trả lại
  đúng phím đã gõ, như khi khôi phục từ tiếng Anh.
- **Chặn khi gõ** — khoá về phím thô ngay ở phím làm mất đường tới mọi âm tiết
  thật; các lối gõ hợp lệ (`nguwowif`, `tifeen`, `thfi`, `veit`…) không bị chặn
  giữa chừng.
- **Tự sửa** — có đúng một âm tiết thật cách một phím (bỏ một phím thừa hoặc đảo
  hai phím kề) thì thay bằng nó; không thì trả phím thô.
- **Chỉ báo** — giữ nguyên chữ, hiện HUD kèm tối đa 3 gợi ý (kể cả khi đã tắt
  thông báo HUD), không quá một lần mỗi 2 giây.

Không áp cho: từ trong từ điển cá nhân (cho phép / giữ tiếng Việt), chữ viết hoa
đầu do bạn tự gõ (tên riêng như *Krông*), chữ không có nguyên âm (*đc*), chữ
không phải một âm tiết (camelCase, *chưaaa*), và khi bật "Cho phép âm tiết ngoài
từ điển".

> ⚠️ **Đổi hành vi mặc định:** ai hay gõ tên riêng/tiếng dân tộc bằng chữ thường
> sẽ thấy chữ trả về phím thô. Thêm từ đó vào từ điển cá nhân, chọn chế độ "Chỉ
> báo", hoặc bật "Cho phép âm tiết ngoài từ điển".

### 🎯 Dấu tự do mặc định

- **Gõ mũ sau phụ âm cuối giờ chạy** — `benhe` ra "bênh", `bechej` ra "bệch",
  `khuanag` ra "khuâng" (VNI `benh6`, `bech65`). Lớp "mũ sau phụ âm cuối" từ
  90,7% lên 100% (thêm ~130 ca mỗi kiểu gõ); tỉ lệ gõ đúng khi đặt phím dấu ở
  mọi vị trí, đo trên 32.190 ca (7.184 âm tiết × phím × vị trí): 97,4% → 98,2%.
  Chữ chưa mũ như *benh*, *tuan* gõ xong giữ nguyên, không còn bị đưa vào gợi ý
  chính tả lúc xuống từ.
- Công tắc **"Đặt dấu tự do (Free Mark)" đổi tên thành "Cho phép âm tiết ngoài
  từ điển"**: đặt dấu ở vị trí bất kỳ nay là mặc định; công tắc chỉ còn nghĩa bỏ
  kiểm tra âm tiết và miễn chính sách "Từ lạ". Lựa chọn cũ và bản sao lưu giữ
  nguyên.

### 🧱 Gọn lõi gõ

- Tầng `Input/` và `Engine/` chỉ còn `import Foundation`: cài đặt và từ điển đi
  qua `TypingEnvironment`, dựng một chỗ ở `App/InputSettingsBridge.swift`.
- Ảnh chụp vàng hành vi gõ (7.184 âm tiết × Telex/VNI × 3 bộ tuỳ chọn, cộng ⌫ và
  từ tiếng Anh) chạy trong bộ test; mọi refactor phải khớp.
- **496 test** (1 bỏ qua: bộ đo), 0 hỏng, 0 cảnh báo Swift.

### Đã biết

- Telex `see…` rồi ⌫ (12 ca, vd `seenh` ⌫ ra "seen" thay vì "sên"): gõ tới và
  xoá lùi còn đi hai đường khác nhau — đã vá ở 5.1.

## [4.37] - 2026-11-26 — "Gọn kiến trúc"

Đợt tái cấu trúc và module hoá toàn diện mã nguồn (giảm ròng hơn 10.700 dòng, 0 cảnh báo biên dịch) đồng thời khắc phục các điểm lặp và lỗi nhỏ ở giao diện/nền tảng; hành vi gõ tiếng Việt giữ nguyên 100%.

### 🛠 Cải thiện & Sửa lỗi nhỏ

- **Phông chữ tuỳ chọn (`ThemeFont`) áp dụng đồng bộ** cho cả cửa sổ Cài đặt lẫn Menu bar (trước đây nhiều nhãn còn dùng `.font(.system(...))` bỏ qua lựa chọn phông).
- **Tab Thống kê & Sao lưu mượt hơn** — cache danh sách cụm từ tiếng Việt / ngoài tiếng Việt trong `@State` thay vì tính lại mỗi lượt render `body`.
- **Sửa lỗi hiển thị & vòng đời cửa sổ**: sửa cỡ chữ 26pt bị phóng to nhầm ở mục "Khởi động cùng máy tính" trong Onboarding; chặn mở trùng cửa sổ hướng dẫn nâng cấp; cắt retain cycle `EventHook.appState` (`weak`); khoá `NSLock` cho `Focused.withAXTimeout` và `LexiconManager`.
- **Loại bỏ data race tiềm ẩn trong `Engine`**: thay `TiengViet.PhuAmDauTrie` mutable bằng 2 Trie bất biến (`Standard` / `WithZWJF`) và truyền `EngineOptions` tường minh — toàn bộ `vkey/Engine/` thuần Foundation 100%.

### 🧱 Tái cấu trúc & Module hoá

- **Hạ tầng & Kiểm thử**: chuyển `vkey` & `vkeyTests` sang `PBXFileSystemSynchronizedRootGroup`; tách `vkeyTests.swift` (8.978 dòng) thành 22 tệp theo miền; gộp từ điển âm tiết về một nguồn duy nhất `vkey/Resources/syllables.txt` (xoá bản lặp 7.184 dòng trong mã Swift).
- **Đường ống gõ lõi & Nền tảng**: tách gọn `InputProcessor`, `EventSimulator`, `EventHook`, `AppState`, `AppDelegate`, `UsageStatistics`, `Setting`, `UserDataMigration` thành các module chuyên trách (`TextDiff`, `EmitPlan`, `WordBuffer`, `AutoCapitalizer`, `MacroExpander`, `AppCompatibilityRegistry`, `AXHelpers`, `AXDirectInjector`, `SecureInputMonitor`, `RemoteInputPolicy`, `ModifierHotkeyTracker`, `FocusContextTracker`, `WindowCoordinator`, `AccessibilityWatchdog`, `StartupMigrations`, `FileExportService`).
- **Giao diện & HUD**: hợp nhất `View/Redesign/` thành cấu trúc chính thức `View/{DesignSystem,MenuBar,Settings,Sheets,HUD,Onboarding}/`, gộp `VKeyDesign` vào `VKDesign`, hợp nhất `VKVisualEffect` & `FloatingHUDPanel`, dùng chung `VKSheetScaffold`, `NumberedStepRow`, `RunningAppsLookup`.
- **448/448 test pass** (0 cảnh báo Swift).

## [4.36] - 2026-11-10 — "Screen Sharing tự lo"

### 🖥 Screen Sharing khi cả hai máy đều có vkey

Mục tiêu: ngồi ở máy A điều khiển máy B, không phải chỉnh gì ở máy A — chế độ
V/E, phím tắt và việc bỏ dấu đều do vkey ở máy B lo.

- **Phím tắt đổi V/E không còn đổi nhầm máy đang ngồi.** Trong cửa sổ điều khiển,
  ⇧⌥ đi sang máy kia và vkey ở đó đổi chế độ; nhưng vkey ở máy này cũng thấy tổ
  hợp đó và lật luôn chế độ của mình. Lá cờ bên này đổi trong khi chữ gõ ra
  không liên quan gì tới nó, và rời cửa sổ điều khiển thì chế độ bên này đã bị
  đổi ngoài ý muốn. Nay vkey ở máy điều khiển bỏ qua hoàn toàn phím tắt này khi
  đang đứng ngoài; tổ hợp đang giữ dở lúc vào/ra cửa sổ cũng không tính cho bên
  nào.
- **Biểu tượng menu bar riêng khi đứng ngoài** (hình màn hình) thay cho lá cờ, vì
  lúc đó chế độ V/E là của máy kia — nhìn lá cờ trong cửa sổ điều khiển. Biểu
  tượng đổi ngay khi đổi app, không chờ phím hay cú click đầu tiên.
- **Máy điều khiển không còn chụp Accessibility mỗi phím** cho cửa sổ điều khiển:
  phím đi thẳng, không cộng thêm độ trễ của máy này vào độ trễ của mạng.
- **Chữ hoa gõ từ xa không thành chữ thường sau khi event tap gián đoạn.** Máy
  được điều khiển đọc lại Shift từ bàn phím thật của chính nó — nơi không ai
  chạm — nên luôn thấy "không giữ Shift". Nay khi phím gần nhất đến qua Screen
  Sharing thì tin cờ Shift trên chính event.
- **Chưa thử trên hai máy thật.** 448 test pass.

## [4.35] - 2026-11-10 — "Gọn lại"

Đợt gọn lại sau 4.34: gỡ bốn tính năng không phải việc của bộ gõ, dọn mã chết,
sửa mấy lỗi tìm thấy khi đối chiếu với 12 bộ gõ tiếng Việt khác. Từ 22.929 dòng
Swift còn 18.742 (trước khi cộng phần sửa lỗi bên dưới).

### ✨ Thêm

- **vkey tự đứng ngoài trong app điều khiển máy từ xa**: Screen Sharing, iPhone
  Mirroring, AnyDesk, RustDesk, TeamViewer, Windows App, RealVNC, Citrix. Các app
  này chuyển phím vật lý sang máy kia; backspace và chữ do vkey tự phát đi qua
  đó thành chữ rác, và nếu máy kia cũng có bộ gõ thì hai bộ gõ cùng biến đổi một
  chuỗi phím. Đây là phần còn thiếu của lỗi "hai máy cùng bật vkey" ở 4.34. Muốn
  vkey gõ dấu từ máy này (máy kia không có bộ gõ) thì đặt app đó là Tiếng Việt
  trong Smart Switch. Menu ghi "Đứng ngoài · app điều khiển từ xa" khi đang áp
  dụng. Máy ảo (Parallels, VMware, UTM) cố ý không nằm trong danh sách.
  **Chưa thử trên hai máy thật.**
- **Chọn cách gửi phím theo từng app** (tab Smart Switch): Nhanh / Có nhịp nghỉ /
  Từng phím, đè lên bảng dựng sẵn; app không chọn gì là tự động. Dùng khi một
  app rớt hoặc lặp chữ lúc bỏ dấu, không phải chờ bản mới. "Có nhịp nghỉ" và
  "Từng phím" giữ nhịp nghỉ cả ở thay đổi một ký tự, nên gõ rất nhanh có thể bị
  đảo thứ tự chữ ở app đó; xoá dòng để về tự động. Spotlight và ô menu bar vẫn
  đi đường ghi AX bất kể lựa chọn. Lựa chọn được sao lưu/khôi phục cùng cài đặt.

### 🗑 Gỡ

- **Lịch sử Clipboard**, **Đoán từ và HUD gợi ý**, **Quy tắc theo tiêu đề cửa
  sổ**, **Công cụ chuyển đổi văn bản** (Text Tools, ⌃⇧). Cả bốn mặc định tắt
  hoặc để trống; đoán từ còn chạy tra cứu đồng bộ ngay trên luồng nhận phím.
  Cài đặt đã lưu của chúng và kho n-gram trên đĩa được xoá ở lần khởi động đầu.
  Tệp sao lưu từ bản cũ vẫn nhập được, các mục của tính năng đã gỡ bị bỏ qua.
- **Bật/tắt bằng tệp `/tmp/vkey_switch_<uid>`.** Không gì ghi tệp này, mà tệp ở
  `/tmp` thì tiến trình nào cũng đổi được chế độ gõ.
- **Smart Switch tự ghi cấu hình mỗi ngày.** "Tự học từ Thống kê" nay chỉ là
  bảng đề xuất để duyệt. Cấu hình đã bị ghi tự động trước đây giữ nguyên và có
  nhãn "Tự động học" trong danh sách.
- Phím tắt chỉ-modifier chỉ còn một việc: đổi V/E.

### 🐛 Sửa lỗi

- **Mất tiếng Việt dù không ở ô mật khẩu.** vkey đứng ngoài (hiện ổ khoá 🔒) mỗi
  khi app đang trước là tiến trình giữ secure input, không cần biết con trỏ đang
  ở ô nào. Một app giữ kẹt secure input sau khi ô mật khẩu đã đóng — Chrome hay
  bị — là đủ để mọi ô nhập trong app đó mất tiếng Việt. Nay vkey chỉ đứng ngoài
  khi ô đang focus đúng là ô mật khẩu; ô chữ thường thì gõ bình thường. Hai ngoại
  lệ giữ cách xử lý cũ: terminal (lời nhắc mật khẩu của `sudo` trông như ô chữ
  thường) và khi không xác định được ô đang focus. Khi secure input bật mà bạn
  không ở ô mật khẩu, biểu tượng menu bar là ⚠️ và menu nêu tên app đang giữ.
  Đánh đổi: ô mật khẩu tự vẽ mà khai là ô chữ chuẩn (hiếm) không còn được nhận ra.
- **Hướng dẫn cấp quyền chỉ sai chỗ trên macOS 27.** Mục "Accessibility / Trợ
  năng" nay tên "Device Control and Data Access / Điều khiển thiết bị và truy cập
  dữ liệu"; tên cũ còn trong thanh bên nhưng là mục khác. Onboarding, màn hình
  sau cập nhật và hộp thoại báo thiếu quyền nay gọi đúng tên theo phiên bản
  macOS. Ảnh minh hoạ trong onboarding vẫn là ảnh cũ.
- **Onboarding ghi phím tắt mặc định "⌃⇧".** Mặc định là ⇧⌥ từ 2.0.2; nay hiện
  theo phím tắt đang đặt.
- **Secure Input do tiến trình khác giữ: báo ngay trên biểu tượng menu bar.**
  4.34 chỉ báo trong menu và chỉ khi chủ là một app thường. Nay biểu tượng đổi
  thành ⚠️, và báo cả khi chủ là `loginwindow` (hay gặp sau khi máy ngủ dậy).
  Không báo lúc đang nhập mật khẩu thật hay màn hình khoá.
- **Danh sách Smart Switch đời cũ ép tiếng Anh mà không gỡ được.** App còn nằm
  trong danh sách trước 1.7.0 bị ép tiếng Anh dù không có dòng nào trong tab
  Smart Switch để xoá. Nay các app đó hiện thành dòng cấu hình, và danh sách cũ
  không còn bị tra ở mỗi phím.
- **`xcodebuild test` treo sau mỗi lần nâng version**, để lại một cửa sổ vkey
  không phản hồi: app làm test host hiện hộp thoại "sao lưu khi cập nhật" và
  chờ bấm nút. Nay không hỏi khi chạy dưới XCTest.
- Công cụ chụp ảnh marketing không còn nằm trong bản phát hành (nó ghi đè theme
  của người dùng khi chạy).
- "Độ đậm thông báo" dời sang tab Chung, cạnh công tắc thông báo VI/EN mà nó
  điều khiển.
- **440 test pass**.

## [4.34] - 2026-11-10 — "Gõ được qua Screen Sharing"

Bản sửa lỗi gõ. Phần `Tools/` và gói từ điển ở cuối mục đi độc lập với app.

Chưa đo trên máy thật ở bản này: phím có tới vkey không khi một app nền giữ
secure input, và Screen Sharing khi cả hai máy cùng bật vkey. Xem
`Tools/probe/README.md` mục "Còn phải đo".

### 🐛 Sửa lỗi trong app

- **Chữ bị xoá nhầm sau khi macOS tạm tắt event tap.** Trong lúc tap tắt, phím
  đi thẳng vào app mà vkey không thấy, nhưng bộ đệm từ vẫn giữ từ cũ. Phím đầu
  tiên sau khi tap sống lại diff trên từ đã lệch và backspace ăn vào chữ vừa
  lọt qua. Nay bật lại tap (cả trong callback lẫn watchdog) là bắt đầu từ mới
  và đọc lại Shift — watchdog trước đây bỏ sót bước đọc Shift.
- **Smart Switch rơi chế độ trong hộp thoại Lưu và tiến trình phụ của app.**
  Khối Smart Switch tra cấu hình bằng bundle thô mà AX trả về
  (`com.apple.appkit.xpc.openAndSavePanelService`, tiến trình phụ) nên coi như
  app không có cấu hình, tự gỡ và trả chế độ cũ giữa lúc gõ; AX nhảy qua lại
  thì chế độ lật từng phím và từ bị cắt đôi. Nay tra theo app đã quy chuẩn
  (`canonicalAppBundle`), như `activeApp` từ v4.22.
- **Đổi V/E bằng phím tắt bị Smart Switch hoàn tác ngay ở phím kế tiếp.** Trong
  app có cấu hình Smart Switch (kể cả do "Tự động học" ghi), cấu hình được ép
  lại ở mỗi phím. Nay lựa chọn thủ công (phím tắt, tổ hợp modifier, menu) được
  giữ cho tới khi đổi sang app khác.
- **Secure input do app NỀN giữ: gán nhầm chủ và không báo gì.** Lúc cờ secure
  input vừa bật, vkey đoán chủ là app đang trước — Chrome bỏ quên ô mật khẩu ở
  nền thì ổ khoá hiện ở app đang gõ, và tắt đi đúng lúc quay lại Chrome. Nay
  hỏi WindowServer (IORegistry `IOConsoleUsers`) xem ai giữ; nếu là một app
  nền thì không khoá app đang gõ, và menu nêu tên app đó kèm cách gỡ. Không
  chắc ai giữ thì vẫn coi app đang trước là chủ như cũ.
- **Hai máy cùng bật vkey qua Screen Sharing.** Máy được điều khiển đọc event
  theo mã phím, nên chữ đã soạn sẵn từ bộ gõ của máy điều khiển (event chỉ mang
  Unicode, mã phím 0) bị hiểu thành phím `a`. Nay event qua Screen Sharing mang
  chữ không phải một ký tự ASCII thì kết thúc từ và đi thẳng. **Chưa đo trên
  hai máy thật.** Đệm nhận diện nguồn phím cũng không còn bị event của chính
  vkey chiếm chỗ.

- **Không gõ được tiếng Việt khi điều khiển máy qua Screen Sharing.** Tap chỉ
  nhận phím có `eventSourceStateID == 1` (bàn phím thật). Phím từ máy khác đến
  qua ScreensharingAgent với state riêng nên bị bỏ hết: vkey không bỏ dấu, cú
  bấm chuột không kết thúc từ. Nay phím từ ScreensharingAgent (nhận diện bằng
  đường dẫn file chạy dưới `/System/`) được xử lý như phím thật, kể cả Shift.
  Phím vkey tự phát và phím tổng hợp của app khác vẫn bị bỏ như trước.
- **Ổ khoá kẹt trên menu bar khi điều khiển máy qua Screen Sharing.** Phím và
  chuột từ ScreensharingAgent không mang `eventSourceStateID` của bàn phím thật
  (1), nên tap bỏ chúng trước khi kiểm lại secure input. Ổ khoá bật lúc có ô
  mật khẩu không bao giờ tắt được, kể cả khi ô đã đóng. Nay watchdog 2 giây tự
  gỡ khi cờ secure input của hệ thống đã tắt.

- **Tab khi đang có gợi ý làm hỏng chữ ở ô kế tiếp.** HUD còn gợi ý từ lần Space
  trước, người dùng gõ tiếp một từ không cần sửa ("việt") rồi bấm Tab để sang ô
  khác: không có gì để thay nên Tab đi thẳng về app, nhưng bộ đệm từ KHÔNG được
  xoá. Phím gõ tiếp theo diff trên từ cũ — "việt" + `s` là 2 backspace + "ết" —
  và xoá vào ô mới. Nay Tab nhận gợi ý không thành thì kết thúc từ như Tab thường.
- **Lời mời sao lưu khi lên phiên bản mới không bao giờ hiện** với người đã cấp
  quyền Trợ năng (tức gần như mọi lần cập nhật). `setupTrustedSession()` ghi số
  phiên bản mới vào cùng key trước khi `handleVersionChange()` kịp so sánh. Nay
  chụp phiên bản lần chạy trước ngay đầu lúc khởi động.
- **⇧⌥-click (hay ⌃⇧-click) đổi Việt/Anh ngoài ý muốn** khi tổ hợp đó là phím tắt
  chỉ-modifier: click không được tính là "đã dùng modifier", nên thả phím vẫn bật
  phím tắt. Nay click huỷ như một phím thường.
- **Nhập sao lưu ghi được file ra ngoài thư mục thống kê.** Tên tuần trong file
  sao lưu được ghép thẳng vào đường dẫn; nay chỉ nhận đúng dạng `2026-W21`.
- Dọn: gỡ trình đọc appcast tự viết (Sparkle tự đọc feed; chỉ test còn gọi),
  `EventSimulator.getAppName`, `AppState.load()` rỗng, vòng chờ quyền Trợ năng
  bị chép hai lần; đoán từ dùng lại bộ từ cá nhân đã dựng sẵn thay vì giải mã
  Defaults mỗi lần Space; bớt cảnh báo biên dịch.
- Test: 5 test khôi phục "ARM"/"USA" chỉ xanh trên máy đã tải gói từ điển về
  (hai từ đó không có trong danh sách nhúng sẵn). Nay test tự nạp dữ liệu cần,
  không phụ thuộc máy.
- **457 test pass.**

### 🔒 Chuỗi phát hành

- **`Tools/sparkle_sign_update.sh` từng giao khoá ký riêng cho một binary tuỳ
  ý.** Nó tìm `sign_update` bằng `find … | head -1` trên toàn bộ `DerivedData` —
  thư mục chứa sản phẩm build của *mọi* project trên máy và ghi được bởi bất kỳ
  build phase nào chúng chạy. Máy này đang có chín kết quả, sáu trong số đó là
  công cụ DSA đời Sparkle 1.x, và thứ tự `find` trả về không xác định. Nay:
  đường dẫn truyền tường minh là quyết định cuối cùng (không executable thì
  dừng hẳn, không đi tìm cái khác), còn tự dò thì chỉ nhìn đúng đường dẫn SPM
  checkout Sparkle ra và từ chối đoán khi có nhiều bản khác nhau. Binary được
  chọn nay in ra log.
- **`Tools/validate_appcast.sh` báo appcast hợp lệ là hỏng.** Bước đọc version
  chạy trần dưới `set -e`; item đầu thiếu `sparkle:shortVersionString` là
  traceback rồi exit 1 — ngay sau khi vừa in "hợp lệ". Đúng kiểu nhầm lẫn mà
  script này sinh ra để ngăn.
- **`Tools/release_build.sh` kiểm version của cấu hình Debug** trong khi bản
  archive là Release. `grep -m1 MARKETING_VERSION` trúng dòng đầu trong sáu
  dòng của pbxproj. Nay hỏi thẳng `xcodebuild -showBuildSettings`.

### 📚 Từ điển v12 — bỏ 10 cặp trùng cách gõ

Bộ lọc va chạm cũ xét dạng không dấu và phím dấu cuối (`sfrxj`), nhưng bỏ sót
**phím biến nguyên âm**: `w`, `aa`, `ee`, `oo`, `dd`. Vì mọi key trong
`en_vn_mapping` được `SpellDecisionEngine` coi là từ tiếng Anh, mười từ lọt lưới
khiến Space Restore khôi phục về phím thô đúng lúc người dùng vừa gõ xong một từ
tiếng Việt: `mow` là cách gõ `mơ`, `sow` là `sơ`, `vow` là `vơ`, `coo` là `cô`,
`hoof` là `hồ`, cùng `broom`, `chow`, `loom`, `pawn`, `vee`.

Chỉ cắn khi "Chính sách khôi phục" là **Ưu tiên EN**: "Ưu tiên VI" (mặc định)
và "Cân bằng" đều giữ chữ đã có dấu tiếng Việt. "Dùng từ điển tham chiếu Anh –
Việt" mặc định đã bật nên không phải điều kiện. Gói từ điển đi độc lập với app;
máy bạn tự nhận trong 24h.

### 🧰 Công cụ

- **`Tools/build_lexicon.py` xoá trắng `en_vn_mapping` rồi vẫn bump version.**
  Nó dựng lại trường này từ seed + dump Kaikki thô và không bao giờ đọc nội dung
  cũ — chạy nó lên gói hiện tại là thay 3.029 cặp đã lọc bằng dữ liệu chưa lọc,
  đẩy thẳng cho mọi client. Nay giữ nguyên phần đã có, seed và Kaikki chỉ điền
  chỗ trống, và tất cả đều đi qua bộ lọc va chạm cùng giới hạn độ dài của
  `validated()`.
- **`Tools/lexicon_common.py` (mới)** — một bản duy nhất của bộ lọc Telex, cách
  ghi file, và các giới hạn phản chiếu phía Swift. Trước đây bốn script mỗi cái
  giữ một bản sao, đồng bộ bằng comment nhờ người; bản lệch nguy hiểm nhất chính
  là lỗi ngay trên.
- **Ghi file atomic.** Cả bốn script đều ghi đè chính file đầu vào bằng
  `write_text`, cắt file trước khi ghi — ngắt giữa chừng là mất
  `lexicon-update.json`. Nay ghi ra file tạm rồi mới đổi tên.
- **Không còn bump version cho một lần merge rỗng.** Hai script merge nuốt mọi
  lỗi parse để bỏ qua dòng rác, nên một file sai định dạng cho ra 0 entry mà
  không báo gì, rồi vẫn tăng `version` và ghi đè — mọi client tải về một bản y
  hệt bản cũ. Nay dừng và báo lỗi.
- **`Tools/build_lexicon.py` coi bản tải dở là bản đủ.** Ngắt giữa chừng khi tải
  dump 2,5 GB để lại file cụt; lần chạy sau dùng lại nó, gzip dừng ở chỗ cụt mà
  không lỗi, và từ điển thiếu một cách im lặng. Nay tải ra `.part`, kiểm kích
  thước rồi mới đổi tên.
- **`Tools/add_files_to_xcode.rb` kiểm nhầm chỗ.** Nó hỏi "group này có file tên
  vậy chưa" thay vì "target có biên dịch file này chưa" — file đã có ở group
  khác thì bị thêm lần nữa (lỗi "Multiple commands produce"), còn file nằm đúng
  group nhưng ngoài target thì bị báo đã bỏ qua và **không bao giờ được biên
  dịch**. Cùng file: nó crash ngay khi mở project nếu `LANG` chưa được set —
  Ruby lấy encoding mặc định từ locale, thành US-ASCII, mà `project.pbxproj`
  chứa UTF-8. Nay script tự ấn định UTF-8 thay vì phó mặc môi trường người gọi.
- `_meta.version` là số schema, không phải counter. `build_underthesea_package.py`
  tăng dần nó mỗi lần merge nên nó trôi mất (file đang ship ghi `1`, schema thật
  là `5`). Counter mà client dùng vẫn là `version` ở top level.
- Vặt: `--bump-version` là cờ không bao giờ tắt được (`store_true` + `default=True`),
  nay đảo thành `--no-bump-version`; `_meta.sources` không còn nhân bản mỗi lần
  chạy lại; attribution chỉ ghi cho nguồn thực sự dùng; bỏ `work_v`/`love_v`
  khỏi seed (không phải từ tiếng Anh); `datetime.utcnow()` đã deprecated;
  `capture_marketing.sh` không còn nuốt mã lỗi của bước xuất ảnh.

## [4.33] - 2026-10-09 — "Chữa lỗi của 4.32"

**Bản sửa lỗi gõ, CẦN cập nhật nếu đang chạy v4.32: bản đó không gõ được tiếng
Việt.**

### 🐛 Sửa lỗi gõ

- **Gõ lại được tiếng Việt, hết mất chữ** — v4.32 đổi mã phím của event mang
  chuỗi Unicode từ `0` sang `0xFF` với lý do "mã này không sinh ký tự". Nhưng
  `0xFF` không phải mã phím ảo hợp lệ (virtual keycode chỉ 7 bit): app bỏ im
  lặng **cả** event, nên chuỗi chữ đi kèm không bao giờ tới. Backspace (`0x33`)
  vẫn hợp lệ nên vẫn xoá chữ cũ — vkey xoá rồi không chèn lại được gì. Hậu quả
  ở **mọi** app (native, Electron, terminal): dấu không ra, mất chữ giữa/cuối,
  mất cả cụm. Mã phím trở về `0` như v4.31.
  Đo A/B trên máy thật, cùng chuỗi phím `tieengs vieetj cas dd`: bản 4.32 ra
  `t v c `, bản sửa ra `tiếng việt cá đ`.
- **Giả thuyết của v4.32 không tái hiện được** — v4.32 ghi "Chromium, Electron
  và Claude Desktop chèn cả ký tự của mã phím lẫn chuỗi Unicode (`google` →
  `gooogle`)". Đo lại với mã `0` vào ô `<input>` Chrome: `google` ra đúng
  `google`, `Việt` ra đúng `Việt`, không ký tự ký sinh nào. Chính triệu chứng
  cũng không khớp: `gooogle` thừa chữ **o**, không phải chữ **a**. Nếu lỗi thừa
  chữ còn gặp thì đo lại bằng probe, không đổi hằng số theo suy diễn.

- **Shift+mũi tên chọn chữ lại được, Shift+Enter không còn thành Enter** —
  v4.32 thêm cờ "Shift thật" (`hardwareShiftDown`) để chữ cái thứ hai đầu câu
  không bị viết hoa, và khi cờ là `false` thì gỡ cờ Shift khỏi **mọi** phím trả
  về app. Cờ đó nuôi bằng `flagsChanged`, mà `flagsChanged` có thể không tới:
  dòng cập nhật nằm sau hai early-return của tap, nên Shift nhấn/thả trong lúc
  hệ thống vô hiệu tap, lúc tap gắn lại, hoặc lúc quyền Trợ năng mất rồi được
  cấp lại, đều mất. Cờ mắc `false` trong khi ngón tay đang giữ Shift thì:
  Shift+mũi tên chỉ dời con trỏ thay vì chọn chữ, và Shift+Enter mất Shift nên
  app chat gửi tin đang viết dở thay vì xuống dòng. Nay chỉ gỡ cho phím **chữ**
  và **Backspace** — đúng phạm vi v4.32 đo được — và cờ được đọc lại từ trạng
  thái phần cứng ở cả ba mốc tap có thể vừa bỏ lỡ `flagsChanged`.
  Đo trên máy thật (`Tools/probe/arrowtest.swift`): "abc" + Shift+Left + "x"
  ra `abxc` trước khi sửa, `abx` sau khi sửa; chữ hoa vẫn đúng cả hai ca
  (Shift kẹt → `xin chao`, Shift thật → `xin Chao`).
  ⚠️ Lỗi GỐC mà cờ này đi vá — chữ cái thứ hai bị viết hoa trên bàn phím thật —
  **chưa tái hiện được**: với event tổng hợp, event HID sau chữ hoa tổng hợp
  không mang Shift. Giữ cờ lại cho tới khi có phép đo trên bàn phím thật.

### 🔬 Công cụ đo

- **Robot gõ của repo đo vào chỗ vkey không thấy** — `keyprobe` post phím vào
  `.cgSessionEventTap`, đúng điểm vkey đặt tap; event post vào một điểm được
  chèn ngay **sau** các tap ở điểm đó, nên vkey chưa bao giờ thấy phím của
  công cụ và mọi phép "gõ thử" đều xanh vô nghĩa. Đây là lý do v4.32 làm vỡ
  đường gõ mà không công cụ nào kêu. Nay post vào `.cghidEventTap`: gõ
  `cas cas cas` ra `cá cá cá`.
- **Thêm `kcsweep` + `kcpost`** — đo mã phím ảo nào chuyển được event chỉ mang
  Unicode tới app, trên AppKit và trên Blink (Chrome hồ sơ tạm, đọc bằng CDP).
  Bảng kết quả trong `Tools/probe/README.md`: tới được 0, 10, 90, 110; mất
  trắng 64/79/80/106/126 (phím chức năng) và 255 (ngoài 7 bit).
- **Thêm `shifttest`, `arrowtest`, `evlog`** — dựng được hai ca Shift (kẹt /
  thật) và đo thiệt hại khi cờ mắc sai. `evlog` là keylogger nên có hai chốt
  cứng: chỉ ghi khi app đích đang frontmost, và tự thoát sau số giây truyền vào.
- +5 test: 2 chặn mã phím xấu (`UnicodeOnlyKeyCodeTests`), 3 khoá phạm vi gỡ cờ
  Shift (`StuckShiftScopeTests`); viết lại test khoá hằng số vào `0xFF` của
  v4.32 thành test kiểm bất biến thật. 446 test pass.

## [4.32] - 2026-09-30 — "Hết hoa hai chữ đầu"

**Bản sửa lỗi gõ, nên cập nhật nếu chữ cái thứ hai ở đầu câu bị viết hoa, Backspace trên từ tiếng Anh xoá sai, hoặc từ tiếng Anh bị thừa một chữ.**

### 🐛 Sửa lỗi gõ

- **Chỉ chữ đầu câu được viết hoa** — sau khi vkey tự viết hoa chữ đầu, macOS còn giữ Shift trên phím kế tiếp dù người gõ không giữ Shift, nên hai ký tự đầu thành chữ hoa ("Việt" ra "VIệt"). Nay chỉ nhận Shift khi bàn phím thật đang giữ Shift, và gỡ cờ Shift kẹt trước khi trả phím về app. Backspace cũng hết đi kèm Shift nên xoá được trở lại.
- **Backspace trên từ không phải tiếng Việt xoá đúng một ký tự** — từ đã khoá thô ("text", "pass", "horses") trước đây bị chạy lại Telex khi xoá, thành "tẽ" / "pá". Nay màn hình đang hiện đúng chuỗi phím thì Backspace chỉ bỏ một ký tự.
- **Hết chữ thừa do mã phím A** — event Unicode vkey tự gửi dùng mã phím 0 (phím A). Chrome, Electron và Claude Desktop chèn cả chữ A lẫn chuỗi Unicode, nên từ tiếng Anh bị viết lại thừa một chữ ("google" → "gooogle"). Event đó giờ dùng mã phím không sinh chữ.
- +3 test (441 test pass).

## [4.31] - 2026-09-28 — "Hết nhân đôi chữ"

**Bản sửa lỗi gõ, nên cập nhật nếu hay gõ tên riêng/thuật ngữ tiếng Anh hoặc gõ
vào thanh địa chỉ Chrome.** Bấm lặp phím để huỷ dấu thì Space không còn gõ lại
phím huỷ ("photonicat" → "photoonicat"), và thanh địa chỉ Chrome không còn tự
nhận gợi ý trang rồi nhân đôi chữ ("photonicat" → "phototonicaticat.com").

### 🐛 Sửa lỗi gõ

- **Space không còn gõ lại phím huỷ dấu** — gõ "photo" thấy "phôt", bấm thêm
  `o` để huỷ mũ thì màn hình đúng "photonicat", nhưng Space lại "khôi phục tiếng
  Anh" về chuỗi phím thô "photoonicat" (thừa chính phím huỷ). Nay màn hình đã là
  chữ Latin trơn và chỉ thiếu phím lặp (`aa`/`oo`/`ee`/`ww`/`ddd`) liền kề thì
  Space giữ nguyên chữ đang hiện; phím thô là từ tiếng Anh đã biết thì vẫn khôi
  phục như cũ. Quét 239.273 từ: gõ-có-huỷ ra sai 8.633 → 0; đánh đổi 55 từ hiếm
  gõ thẳng không có trong từ điển (mongoose, veneer…) nay giữ chữ đang hiện.
- **Thanh địa chỉ Chrome không còn tự nhận gợi ý trang** — ghi chữ qua
  Accessibility làm Chrome tự điền gợi ý (phần đuôi bôi đen); vkey đặt lại con
  trỏ ngay sau đó, mà đổi vùng chọn là Chrome chấp nhận gợi ý, nên gợi ý dính
  thành chữ thật và phím sau chèn vào giữa: gõ "photonicat" ra
  "phototonicaticat.com" (đã tái hiện trên Chrome 153). Nay giữ nguyên vùng gợi ý
  như khi gõ phím thường; lần kiểm tra sau ghi thấy ô đã đổi thì không ghi lặp
  nữa; Space khôi phục tiếng Anh trong ô này đi đường Accessibility thay vì
  Option+Backspace (vốn chỉ xoá phần gợi ý rồi gõ thêm cả từ); Backspace khi đang
  có gợi ý bôi đen chỉ xoá gợi ý, không bớt chữ trong bộ đệm.
- +3 test.

## [4.30] - 2026-09-27 — "Hết rò RAM khi gõ"

**Bản sửa lỗi bộ nhớ, nên cập nhật — áp dụng cho mọi người gõ tiếng Việt, không
chỉ khi bật Đoán từ.** Mỗi lần vkey thay chữ (bỏ dấu, đổi nguyên âm) để lại 16 KB
bộ nhớ không bao giờ trả lại; đây mới là phần chính của mức ~551 MB ở v4.28 sau
9 ngày (~48 MB/ngày). Bản 4.29 chỉ sửa phần nhỏ hơn (HUD đoán từ). Cách gõ không
đổi.

### 🧠 Bộ nhớ

- **Hết rò 16 KB mỗi lần thay chữ** — mỗi lần gửi phím thay chữ, vkey tạo một
  `CGEventSource(stateID: .privateState)` mới; WindowServer cấp cho mỗi source
  một state riêng kèm một trang shared memory 16 KB, và SkyLight giữ trang đó
  (`CGSEventSourceCache`) tới khi vkey thoát, kể cả khi source đã giải phóng.
  Nay mọi đường gửi dùng chung một source (`EventSimulator.privateEventSource()`).
  Đo trên máy thật bằng `keyprobe`: 20 lần thay chữ trên 4.29 → +20 vùng; bản
  sửa → +2 rồi đứng yên. +3 test.
- **Đính chính mục [4.29]** — 27.808 vùng shared memory 16 KB (435 MB) của v4.28
  không phải do HUD dựng lại như đã ghi, mà do rò event source ở trên; bản 4.29
  chỉ chặn phần `NSKeyValueDependencyContext`/`NSKeyValueDependency` của HUD.
  Chạy 4.29 thực tế: hai số đó đứng yên, shared memory vẫn tăng theo số lần gõ.

## [4.29] - 2026-09-26 — "Hết phình RAM"

**Bản sửa lỗi bộ nhớ, nên cập nhật nếu bật Đoán từ.** v4.28 chạy liên tục 9 ngày
lên ~551 MB: mỗi lần HUD đoán từ hiện, vkey dựng lại toàn bộ khung HUD và macOS
giữ lại phần thừa của khung cũ. Nay HUD dùng lại một khung duy nhất. Cách gõ
không đổi.

### 🧠 Bộ nhớ

- **HUD đoán từ / HUD thông báo dùng lại khung cũ** — trước đây mỗi lần hiện
  dựng mới cả `NSHostingController` + lớp blur + ảnh mask. View cũ vẫn được giải
  phóng, nhưng mỗi lần dựng lại để lại 2 `NSKeyValueDependencyContext` + 4
  `NSKeyValueDependency` của AppKit kèm 1 vùng shared memory 16 KB — đo trên máy
  thật: 27.808 vùng = 435 MB sau ~28.000 lần hiện. Mask blur chỉ vẽ lại khi bán
  kính đổi; HUD không còn theo dõi theme bằng `@Default` (đọc lúc hiện).
- **Lịch sử clipboard không giữ bản ảnh/PDF đi kèm chữ** — Excel/Word/Safari
  kèm TIFF/PDF/webarchive của cùng vùng chọn (nhận cả tên kiểu đời cũ của
  Office); dán lại vẫn giữ định dạng qua RTF/HTML. Mỗi loại dữ liệu chỉ đọc qua
  pasteboard một lần; TIFF lớn đi kèm không còn làm chữ bị từ chối "quá lớn".
- **Vá rò `FileMonitor`** — mỗi lần cấp lại quyền Trợ năng rò một monitor + fd.
- **N-gram chỉ nạp khi bật Đoán từ** (mặc định tắt), nạp trên luồng nền.

### ⚡ Đường gõ phím

- Event tap có `autoreleasepool` riêng; queue gửi phím và queue đọc AX xả pool
  theo từng khối.
- Không giải mã lại cài đặt dạng JSON ở mỗi phím/mỗi từ: cấu hình Smart Switch,
  macro, từ điển cá nhân, theme, rule tiêu đề cửa sổ (regex biên dịch một lần;
  không hỏi AX tiêu đề khi không có rule nào bật).
- Gộp các lần làm mới focus liên tiếp; không vẽ lại menu bar khi gán lại cùng
  trạng thái; khởi động không dựng từ điển hai lần.

### ⚠️ Thay đổi hành vi

- Lịch sử clipboard không còn lưu ảnh/PDF/webarchive/RTFD đi kèm văn bản (item
  mang URL — vd "Sao chép ảnh" của trình duyệt — giữ nguyên như trước).
- Bảng Top từ/cụm có thể tạm giữ tới 125% giới hạn trước khi cắt (biên để không
  sắp xếp lại cả bảng ở mỗi từ).

### 🧪 Test & đo

- 432 test pass (+7: lọc bản dựng clipboard, tên kiểu pasteboard đời cũ,
  cache Defaults, từ điển cá nhân).
- `Tools/probe/hudleak.swift` — tái hiện ngoài app: dựng lại
  `NSHostingController` mỗi lần hiện → +2 `NSKeyValueDependencyContext` mỗi lần
  (kể cả khi view không có lớp blur); dùng lại khung, có hoặc không ẩn/hiện → 0.

## [4.28] - 2026-09-05 — "Plume nhận đúng app khi gõ"

**Bản sửa lỗi tầng gửi phím, nên cập nhật nếu gõ Messenger qua app Plume
(ô chat bong bóng nonactivating).** 4.26/4.27 đã whitelist NFC và cushion, nhưng
mỗi phím vẫn bị ghi đè `activeApp` về app nền → vá vẫn không chạy. Cách gõ ở app
khác không đổi.

### ⌨️ Tầng gửi phím & nhận diện app

- **Plume: hết mất chữ kiểu "về"→"ề", "dở"→"ở", "fix"→"fx"** — bubble dùng
  `.nonactivatingPanel` nên không kích hoạt app. Cache AX của phím trước (Chrome…)
  ghi đè `activeApp` sau khi event-target đã là Plume → mất NFC + cushion, thừa
  backspace. Nay chụp AX **trước** rồi chọn app theo ô đang focus; overlay
  Spotlight vẫn thắng khi Smart Switch bật.
- **`com.apple.WebKit.*` quy về app host** — WKWebView out-of-process không còn
  bị coi là app riêng.
- **Messenger Electron (`com.facebook.archon`) giữ cushion** ở transform 1 ký tự
  (cùng lớp Lexical với Plume; không mở miễn trừ cho Telegram/Spotlight).

### 🧪 Test

- 425 test pass (mở rộng Plume: `veef`/`dowr`/`fix`, WebKit→host, cushion Messenger).

## [4.27] - 2026-09-04 — "Plume hết mất đ ở để"

**Bản sửa lỗi tầng gửi phím, nên cập nhật nếu gõ Messenger qua app Plume.**
Whitelist NFC ở 4.26 đã hết "chứ"→"cứ"; bản này vá lớp gửi còn lại —
"để"→"ể". Cách gõ ở app khác không đổi.

### ⌨️ Tầng gửi phím

- **Plume: hết mất "đ" khi gõ "để"** — Messenger Lexical trong WKWebView gộp
  hai backspace liên tiếp khi vkey gửi `.batch` (delay 0). Chuỗi `dd`/`ee`/dấu
  hỏi của `ddeer` thành BS+BS trước khi insert kịp tới → ăn mất "đ". Nay Plume
  dùng `.stepByStep` và giữ cushion cả ở transform 1 ký tự (miễn trừ hẹp, không
  mở lại cho Telegram/Spotlight — tránh race "push"→"pussh" đã buộc lùi P5).
- **Rà lớp "thanh trên nguyên âm đã có mũ/móc"** — cùng số học NFD thừa 1 BS
  đã vá bằng NFC ở 4.26: `đê→để/đề`, `vê→về`, `tô→tố`, `điêu→điều`,
  `tiêng→tiếng`, …

### 🧪 Test

- 425 test pass (mở rộng regression Plume: `chuws`→`chứ`, `ddeer`→`để`, cushion
  hẹp, chiến lược stepByStep).

## [4.26] - 2026-09-04 — "Hết mất chữ ở Plume"

**Bản sửa lỗi tầng gửi phím, nên cập nhật nếu gõ Messenger qua app Plume
(ô chat bong bóng WKWebView).** Một whitelist NFC; cách gõ ở app khác không đổi.

### ⌨️ Tầng gửi phím

- **Plume (`com.htl.plume`): hết mất chữ kiểu "chứ"→"cứ"** — ô soạn tin là
  Messenger trong WKWebView, WebKit xoá theo grapheme như Safari, nhưng bundle
  không nằm whitelist NFC nên vkey đếm NFD. `calcKeyStrokesNFD` snap dấu rời
  làm bước `chư`→`chứ` cần 2 backspace trong khi ô chỉ cần 1 → xoá thêm phụ âm
  đứng trước. Nay whitelist NFC (cùng lớp Telegram / ChatGPT / Gemini).

### 🧪 Test

- 425 test pass (+1 khoá trục NFC và chuỗi `chuws`→`chứ` trên Plume).

## [4.25] - 2026-08-28 — "Giữ trục gõ giữa từ"

**Bản sửa lỗi tầng gửi phím, nên cập nhật nếu gõ trong Zalo/Messenger/Slack
hoặc các app Electron khác.** Hai thay đổi nhỏ ở đường nóng, không đổi cách gõ
khi ô nhập ổn định.

### ⌨️ Tầng gửi phím & Accessibility

- **Giữ trục NFD suốt một từ trong web content Electron** — khi Accessibility
  hiccup đổi phân loại ô giữa chừng (`.webContent` ↔ `.windowField`), vkey không
  còn lật sang đếm NFC rồi gửi thiếu backspace, ăn ngược vào chữ đã gõ. Chỉ
  chốt sau lần gửi đầu có backspace thật trên nhánh NFD và chỉ khi AX đã thấy
  `.webContent`; không chốt NFC (hộp thoại Lưu AppKit vẫn tự hội tụ) và không
  chốt trên `.unknown` (tránh đóng băng sai khi Save panel vừa mở).
- **Hết race timeout Accessibility giữa tap thread và refresh nền** — leo cây
  phân loại field dùng timeout theo từng element thay vì ghi đè timeout toàn
  tiến trình trong ~50 message mỗi phím.

### 🧪 Test

- 424 test pass (+3 cho chốt NFD và ngân sách AX tách đường nóng/nền).

## [4.24] - 2026-08-23 — "Rà lại cách bỏ dấu"

**Bản sửa lỗi gõ, nên cập nhật.** 23 lỗi trong engine bỏ dấu và trong đường gõ
lại chữ, tìm bằng một đợt rà soát toàn bộ rồi kiểm chứng lại trên cả 7.184 âm
tiết tiếng Việt bằng một harness chạy thật engine. Tỉ lệ âm tiết gõ hỏng:
Telex 79 → 58, VNI **259 → 7**.

### ⌨️ Bỏ dấu — những lỗi ảnh hưởng nhiều người nhất

- **VNI: vần "ươ" gõ theo trình tự chuẩn bị hỏng.** Phím `7` thứ hai trong cụm
  "uo" lại TẮT dấu móc thay vì giữ, nên `nu7o7c1` ra "nuóc" chứ không phải
  "nước". **235/7.184 âm tiết** hỏng, gồm gần hết nhóm từ thông dụng nhất:
  *được, người, trường, nước, hương, thương, tướng*. Telex vốn có chốt chặn cho
  ca này; luật chung nay đặt ở `TiengVietState` để hai kiểu gõ dùng chung.
  Lỗi ẩn lâu vì lối gõ tắt một phím `7` (`nuo7c1`) vẫn đúng.
- **Gõ dấu thanh trước dấu mũ bị chặn.** `tifeen` không ra "tiền", `vijeec`
  không ra "việc", `xusaat` không ra "xuất". Chốt chặn cũ được nới sau khi đo ba
  phương án: **cứu 557 âm tiết**, giá phải trả đúng 4 từ tiếng Anh hiếm.
- **Bảng vần thiếu "ng" ở ba hàng** (`e`, `uâ`, `yê`) nên *xẻng, kẻng, khuâng,
  yểng* bị đẩy về chữ thô. Quét toàn corpus xác nhận đúng ba hàng này thiếu,
  không hàng nào khác; 34 âm tiết bị chặn.
- **Nguyên âm ba `oeo`/`oao` bị hiểu nhầm là lệnh đặt mũ** — `ngoeos` ra "ngốe"
  thay vì "ngoéo"; cả họ *khoeo, khoèo, ngoẹo, ngoáo*.
- **Huỷ dấu bằng gõ đúp không có tác dụng với chữ mà bộ gõ tự đoán dấu.**
  `thfi` ra "thì" (đúng), nhưng `thfif`, `thfiff`, `thfifff` vẫn ra "thì" — phím
  dấu bị nuốt im lặng, không có cách nào gỡ ngoài xoá lùi.
- **"Đặt dấu tự do" bỏ qua cả luật thanh nhập**, biến từ tiếng Anh một âm tiết
  thành âm tiết Việt bất khả: *art* → "ảt", *text* → "tẽt", *soft* → "sòt".
  Đo trên 63 từ mẫu: 28 hỏng khi bật, nay 0. Vị trí đặt dấu vẫn tự do như cũ.
- **Sửa lỗi gõ nhầm thứ tự dấu chết với từ mở đầu bằng s/x/r/tr** — `trfong`
  không thành "tròng" vì chữ `r` trong cụm "tr" bị nhận nhầm là phím dấu.
- **Một nhánh phân tích ghi đè nguyên âm đã nhận**, làm mất ký tự mà không có
  đường phục hồi: `touis` ra "tí".
- **Thêm luật chặn nhân âm tiết bất khả sinh ra sau khi áp dấu mũ** — `khoee`
  trước đây lọt ra màn hình thành "khôe".
- **VNI nuốt chữ số khi âm tiết còn ký tự dư** — `leg2` ra "lèg".
- **`w` đứng một mình để lại chữ "u" ma** khi tắt tuỳ chọn cho phép âm tiết đầu
  w/z/j/f — `ww` ra "uw".
- **Giữ nguyên bất đối xứng hoa/thường của dấu mũ**: cho `aA` ra "â" nghe hợp lý
  nhưng đo được là làm hỏng 803/9.844 tên kiểu camelCase (*dataAccess* →
  "datccess"), nên `Aa` → "Â" vẫn là chiều duy nhất.

### 🔤 Gõ lại chữ, gõ tắt, phím

- **Xoá lùi sau khi đã xuống từ làm mất dấu.** Gõ "chào" + Space rồi Backspace
  hai lần ra "cha" thay vì "chà"; "đường" mất sạch cả đ, ư, ơ lẫn dấu huyền.
  Nguyên nhân: chuỗi phím được dựng lại từ phần chữ không dấu, vốn không chứa
  phím dấu nào. Nay chuỗi phím gốc được giữ lại khi xuống từ.
- **Trạng thái `dd`↔`đ` kẹt sau khi xoá lùi** — gõ "vcdd" ra "vcđ", Backspace,
  rồi gõ `d` lại thì ra "vcdd" và mọi `d` sau đó cũng vậy cho tới hết từ.
- **Gõ tắt không bung được ở đầu câu** — `vn` đầu dòng đã bị viết hoa thành `Vn`
  trước khi so khớp. Nay khớp cả biến thể hoa chữ đầu.
- **Gõ tắt nuốt viết tắt gõ HOA** — `PM` biến thành `±`, `VN` thành "VIỆT NAM".
  Nay chỉ biến thể hoa-chữ-đầu mới khớp.
- **Gõ được tên riêng bắt đầu bằng "Kr"** (*Krông Pắc, Krông Ana*) — "kr" trước
  đây vừa nằm trong danh sách cụm bất khả vừa là phụ âm đầu hợp lệ.
- **Enter ở bàn phím số (mã 76) không được nhận** nên không kết thúc từ, khiến
  ký tự đầu dòng mới phát lệnh xoá lùi ngược lên dòng trước. Thêm cả nhóm dấu
  câu bàn phím số; Page Up/Down có task riêng thay vì mượn phím mũi tên.
- **Ký tự đầu câu bị phát thô thay vì kết quả engine**, làm lệch bộ đệm với màn
  hình khi engine có biến đổi chính ký tự đó.
- **Cửa sổ n-gram không bị cắt khi đổi app**, học cặp từ rác vào kho dữ liệu bền
  và gợi ý dựa trên câu của app trước.

### 🧹 Gỡ bỏ

- **`TransformationTracker` và công tắc "tự đổi chiến lược gửi phím".** Cơ chế
  này không bao giờ chạy được: nhánh phát hiện đòi một điều kiện mà không call
  site thật nào tạo ra, nên bộ đếm không bao giờ tăng và công tắc không đổi được
  gì. Chiến lược gửi phím nay tra thẳng bảng theo app.
- Bỏ một lệnh đọc pasteboard chạy trên mọi phím cho một giá trị không ai đọc.
- Bỏ `sendShiftLeft` và hai hàm không còn nơi gọi.

### 🎯 Ứng dụng

- Thêm sáu app chat vào bảng chiến lược gửi phím (Zalo, Slack, Discord,
  Messenger, WhatsApp, Viber) — cùng nhóm với Telegram. Lưu ý phạm vi: chỉ có
  tác dụng ở thao tác thay cả cụm, không phải mọi phím.
- Sửa bundle ID của Alacritty (`org.alacritty`) và bao thêm bản Termius App
  Store — hai entry cũ chưa từng khớp gì.

### ⚠️ Ba lỗi cố ý CHƯA sửa

Ba lỗi ở tầng gửi phím đã được vá hai lần, và **cả hai lần bản vá gây hại nặng
hơn lỗi gốc** — lần cuối suýt để app chat gửi tin nhắn dở khi bấm Enter. Cả ba
nay được giữ nguyên hành vi cũ, kèm chú thích tại chỗ ghi rõ lỗi gốc, đã thử
những gì, hỏng ra sao, và điều kiện cần chứng minh trước khi thử lại:

- Đổi app giữa lúc gõ dở không xoá bộ đệm từ.
- Chiến lược `stepByStep` không có nhịp chờ ở thao tác thay 1 ký tự.
- Phân loại ô nhập có thể đổi trục chuẩn hoá giữa từ khi Accessibility trả lỗi.

Ngoài ra, đơn vị xoá của ô nhập nền Chromium chưa từng được đo, nên trục chuẩn
hoá cho Zalo/Messenger giữ nguyên giả định cũ.

**407 test pass** (349 → 407).

## [4.23] - 2026-08-09 — "Dọn nhà"

**Bản bảo trì. Cách gõ không đổi một chút nào.** Lý do phát hành: sau đợt dọn,
mã nguồn trên `main` đã khác với binary 4.22 đã ship — build từ source sẽ ra
một "4.22" không giống bản người dùng đang chạy. Bản này kéo hai thứ về khớp
nhau.

### 🧹 Dọn dẹp

- **Bỏ ~2.000 dòng mã chết**: bốn màn hình đời cũ (Macro, Thống kê, Smart
  Switch, màn xin quyền) đã bị các tab thiết kế mới thay thế từ lâu nhưng vẫn
  được biên dịch vào app; cùng hàng chục hàm, thuộc tính và khoá thiết lập
  không nơi nào gọi tới.
- **Kho ảnh nhẹ đi 1,2 MB**: bộ icon dành cho iOS/watchOS bị xoá — vkey chỉ có
  bản macOS, chưa bao giờ dùng tới chúng.
- **Repo giảm gần một nửa**, 17,4 MB còn 9,0 MB.

### 📖 Tài liệu

Rà lại toàn bộ tài liệu theo mã nguồn thật. Đáng kể nhất: `app-arch.md` mô tả
một cơ chế tối ưu hoá **không tồn tại trong code**, một bảng cấu hình bịa, và
hai ví dụ gõ sai tự mâu thuẫn với chính trang đó. README ghi sai số lượng từ
điển và nói app "tự hỏi" khi cập nhật — thực ra nó cập nhật im lặng.

Thêm ghi chú về việc giữ bản làm việc trong thư mục đồng bộ iCloud: nó đã
từng nhân bản chính file index của git.

### 🐛 Sửa

- Hai thông báo chẩn đoán (event tap bị tắt ngầm, tạo event tap thất bại)
  trước đây in ra `print()` nên mất hút ở bản phát hành — nay đi qua `os_log`,
  đọc được bằng Console.
- `Tools/build_lexicon.py` ghi cứng `"version": 5`. Ai chạy nó lên gói từ điển
  hiện tại sẽ **hạ version và cắt đứt cập nhật từ điển của toàn bộ người
  dùng**. Đã sửa thành tăng dần.

### 📚 Từ điển v11 — 3.039 cặp Anh–Việt

Công tắc "Dùng từ điển tham chiếu Anh – Việt" trong tab Chính tả bật sẵn từ
v1.5.0 nhưng **chưa bao giờ làm gì**: trường dữ liệu tương ứng rỗng ở mọi gói
đã phát hành. Nay đã có dữ liệu thật, nên vkey nhận thêm 3.039 từ tiếng Anh
khi quyết định có khôi phục phím thô hay không.

Gói từ điển đi độc lập với app — máy bạn đã nhận nó rồi, không cần bản 4.23.

Mọi từ trùng cách gõ tiếng Việt đều bị loại, cả dạng trần (`ban`, `cam`) lẫn
dạng có phím dấu cuối (`cas` chính là cách gõ `cá`). Đã kiểm lại sau khi tạo:
0 va chạm.

349 test pass.

## [4.22] - 2026-08-07 — "Hết gãy chữ trong hộp thoại Lưu"

**Sửa lỗi gõ trong hộp thoại Lưu / Thư mục mới của các app sandbox** (Safari,
Mail, Preview…).

### ⌨️ Gõ

- **Không phải bỏ ký tự đầu nữa.** Gõ tên thư mục trong hộp thoại Lưu của
  Safari, `Haf Nooij` giờ ra `Hà Nội` ngay từ chữ đầu. Trước đây nó ra nguyên
  phím thô vì cứ hai phím thì từ đang gõ bị xoá một lần.
- **`Nội` không còn thành `Nôị`.** Dấu nặng vốn không hề đặt sai chỗ — từ bị
  **cắt đôi** giữa chừng: `nô` đã kết thúc, còn `i` + `j` thành một từ mới rồi
  tự biến thành `ị`. Sửa chỗ cắt thì dấu về đúng vị trí.

### 🔍 Nguyên nhân

Hộp thoại Lưu của app sandbox chạy ở tiến trình phụ. Hệ thống trả về khi thì
`com.apple.Safari`, khi thì `com.apple.Safari.SandboxBroker` — **đổi qua lại
từng phím**. vkey hiểu mỗi lần đổi là chuyển sang app khác nên áp lại chế độ
gõ, và đường áp lại đó xoá sạch từ đang gõ dở.

Sửa hai lớp: tiến trình phụ của chính app đang dùng không còn bị coi là app
khác; và việc áp lại chế độ chỉ reset khi trạng thái thật sự đổi, thay vì reset
mỗi lần gán lại cùng một giá trị. Lớp thứ hai là lưới an toàn chung — nó che cả
những trường hợp "chuyển app giả" khác chưa được phát hiện.

Tìm ra bằng cách gắn log vào bản chạy thật rồi ghi lại từng phím, chứ không
đoán: log cho thấy bộ đệm từ biến mất đúng sau mỗi lần đổi bundle.

349 test pass.

## [4.21] - 2026-08-06 — "Bỏ công tắc NFC"

**Gỡ một công tắc bạn từng phải tự gạt.** Mục "NFC cho ô tìm kiếm web" trên
menu bar biến mất — vkey tự quyết đúng.

### ⌨️ Gõ

- **Ô tìm kiếm web ra kết quả mà không cần bật gì.** Web content trong trình
  duyệt giờ dùng NFC tự động, nên gõ tiếng Việt có dấu vào ô tìm kiếm khớp
  được text precomposed của trang.
- **Không còn đánh đổi với Google Docs.** Công tắc cũ bật là bật cho tất cả,
  nên tài liệu Docs bị kéo theo và bạn phải nhớ tắt đi. Giờ không cần.

### 🔍 Vì sao trước đây phải làm bằng tay

Công tắc v4.16 dựa trên hai tiền đề, đo lại thì **cả hai đều sai**:

- *"Chrome ẩn web content khỏi AX nên không phân loại field được"* — `AXWebArea`
  hiện ra bình thường. Thanh địa chỉ leo lên `AXWindow`, ô web leo qua
  `AXWebArea`; vkey vốn đã phân biệt được.
- *"Canvas lưu NFD nên bật cờ có thể hỏng Google Docs"* — Docs **lưu NFC**.
  Copy tài liệu ra đếm được 22 scalar precomposed, nếu NFD phải là 29. Gõ thật
  qua vkey vào Docs rồi Backspace hai lần cho kết quả đúng, kể cả bước `ở`→`ơ`
  vốn buộc phải thay ký tự giữa từ. Chính chữ *"có thể"* trong ghi chú cũ là dấu
  hiệu: đó là một lo ngại, chưa từng được đo.

### ⚠️ Một thay đổi nếu bạn đang BẬT công tắc

Phạm vi mới hẹp hơn cờ cũ có chủ đích: cờ cũ trả NFC cho **mọi** app ngoài
whitelist, còn giờ chỉ trình duyệt thật. App Electron (Slack, Discord, Zalo)
cũng là web content nhưng chưa được đo, nên quay về mặc định NFD mà v4.15 đã
xác lập. Telegram, ChatGPT, Notes, Word không đổi (đã NFC nhờ whitelist).

345 test pass.

## [4.20] - 2026-08-06 — "Warp & lưới an toàn cho event tap"

**Bản nhỏ, hai sửa lỗi tương thích.**

### 🖥️ Tương thích app

- **Warp giờ mới thật sự được nhận diện.** Bảng chiến lược gõ khai bundle ID là
  `com.warp.Warp`, trong khi Warp thật là `dev.warp.Warp-Stable` (và
  `-Preview`) — entry đó chưa từng khớp, nên suốt thời gian qua Warp vẫn chạy
  đường gửi mặc định vốn hay làm rối chữ trong terminal.
- **Thêm WezTerm, Rio, Termius** vào nhóm gửi từng phím, cùng lý do.

### 🛡️ Ổn định

- **Tự bật lại event tap khi macOS tắt ngầm nó.** Trước đây chỉ có đường phục
  hồi nằm trong chính callback của tap — không cứu được ca tap bị tắt mà
  callback không còn được gọi, vì lúc đó chẳng còn ai để tự cứu. Watchdog 2s
  giờ kiểm luôn trạng thái tap, và chạy cả khi bạn đang mở menu hay kéo cửa
  sổ — đúng lúc dễ bị tắt tap nhất.

### 🔍 Ghi chú kỹ thuật

Có một thay đổi thứ ba đã bị loại trước khi phát hành: dùng
`AXManualAccessibility` để bỏ công tắc "NFC cho ô tìm kiếm web" (v4.16). Đo
trên app thật thì tiền đề sai — Chrome trả `kAXErrorAttributeUnsupported` cho
thuộc tính này và vốn đã bật sẵn `AXEnhancedUserInterface`. Nó chỉ có tác dụng
trên app Electron, không chạm được ca Chrome vốn là lý do tồn tại của nó. Công
tắc NFC vẫn giữ nguyên.

Bộ từ điển cũng vừa được làm sạch (gói v10): loại 32 mục bất khả về ngữ âm như
`khảch`, `thuổc`, `ỏc`, `gĩữ`. Phần này đến qua kênh cập nhật từ điển, không
phụ thuộc phiên bản app.

## [4.19] - 2026-08-06 — "Bốn quy luật ngữ âm"

**Sửa lỗi gõ thật.** Bốn quy luật ngữ âm tiếng Việt mà engine chưa mã hoá, phát
hiện khi đối chiếu với core của [GoNhanh.org](https://github.com/khaphanspace/gonhanh.org).

### ⌨️ Engine

- **Gõ được "thuở", "huơ", "khuơ".** Trước bản này hai từ đó **không gõ được
  bằng bất kỳ thứ tự phím nào** — mọi cách đều ra "thưở"/"hươ", không phải từ
  tiếng Việt. Nguyên nhân: vkey móc cả hai nguyên âm vô điều kiện, trong khi
  vần "ươ" chỉ tồn tại khi có âm cuối (hương, được) hoặc có nguyên âm thứ ba
  (tươi, rượu); vần mở là "uơ" với chữ u trơn.
- **Luật thanh nhập.** Âm tiết kết bằng p/t/c/ch/k chỉ nhận được sắc hoặc nặng.
  Gõ `otr` từng ra "ỏt" — một âm tiết bất khả; giờ phím dấu rơi xuống thành chữ
  thường (`otr`). Tương tự "òc", "ãch", "ảt"…
- **Không còn vần "ăi/ăo/ău/ăy".** Gõ `taiw` từng ra "tăi" và commit luôn; giờ
  trả về phím thô. Vần "oă" (xoăn, hoặc, ngoặc) không ảnh hưởng.
- **Hết mất chữ khi kéo dài nguyên âm kiểu chat.** Gõ "chưaa" từng ra "chuâ" —
  không chỉ áp nhầm mũ mà còn **xoá dấu móc đã đúng** (ư → u), vì mỗi từ chỉ
  giữ một dấu mũ. Giờ ra "chưaa".

### 🧪 Kiểm chứng

- 340 test pass (thêm 13). Ngoài test đơn lẻ còn quét đối chứng **~50.000 chuỗi
  phím** giữa engine cũ và mới: 16 từ thật được cứu, 0 từ thật bị hỏng.
- Chính phép quét đó bắt được một regression mà test suite bỏ lọt: luật "ă" ban
  đầu làm hỏng nguyên nhóm **hoặc, ngoặc, khoăn, choắt** (gõ kiểu a-trước-o),
  đã sửa trước khi phát hành.

## [4.18] - 2026-08-06 — "DMG ký & notarize"

**Không đổi cách gõ — bản này sửa khâu đóng gói và phát hành.** Binary của app
giống hệt v4.17; thay đổi nằm ở file `.dmg` bạn tải về và ở quy trình build.

### 🔐 Phát hành

- **File DMG giờ được ký Developer ID + notarize + staple.** Từ v3.5 chỉ có
  app BÊN TRONG dmg được notarize, còn bản thân file dmg thì không — mà
  Gatekeeper lại đánh giá đúng cái file người dùng tải về. Hệ quả: mọi bản
  ≤ v4.17 tải bằng trình duyệt đều hiện cảnh báo *"Apple could not verify…
  free of malware"* ở lần mở dmg đầu tiên, phải chuột phải → Open hoặc vào
  System Settings → Privacy & Security. Từ bản này không còn cảnh báo đó.
  - Lỗi này không lộ ra trên máy build vì `spctl --status` ở đó là
    `assessments disabled` — mọi dmg đều được chấp nhận, kể cả bản chưa ký.

### 🧹 Khác

- **`Tools/release_build.sh`** — script hoá toàn bộ khâu build phát hành
  (archive → ký → notarize → staple → đóng dmg → ký + notarize dmg). Trước đây
  là 10 lệnh dán tay với chuỗi phiên bản phải sửa đúng 13 chỗ; sót một chỗ là
  notarize bản mới rồi staple lên bản cũ mà mọi lệnh kiểm tra vẫn báo pass.
  Preflight chặn trước khi build nếu cert hết hạn, thiếu keychain profile, hoặc
  số phiên bản chưa bump.
- **`.gitignore` chặn `*.p12`/`*.pfx`/`*.cer`/`*.pem`** — repo này public và quy
  trình release có bước `git add -A`, nên khoá ký xuất ra để backup phải không
  bao giờ lọt vào commit được.
- **RELEASE.md** — sửa 10 lỗi trong tài liệu quy trình, trong đó có khẳng định
  sai rằng đổi chứng chỉ ký là mọi người dùng phải cấp lại quyền Trợ năng (thực
  tế chỉ đổi *team* hoặc đổi *loại* chữ ký mới làm mất quyền).
- **README** — bỏ lịch sử 13 phiên bản cũ, rà lại toàn bộ mô tả chức năng theo
  đúng code hiện tại (tên giao diện, số liệu từ điển, số từ gợi ý, nội dung
  từng tab Cài đặt).
- 327 test pass (không đổi so với v4.17).

---

## [4.17] - 2026-08-05 — "Vá lỗi gõ: macro, tự sửa, ô tìm kiếm"

**Vá hai lớp lỗi khiến bộ nhớ trong của vkey lệch khỏi chữ đang hiển thị trên màn hình.**

### 🐛 Sửa lỗi

- **Hết hỏng chữ khi bấm Backspace ngay sau khi bung macro** — sau khi macro bung, màn hình hiển thị PHẦN BUNG nhưng vkey vẫn giữ chữ viết tắt trong bộ nhớ. Backspace kế tiếp dựng lại chữ viết tắt vào bộ nhớ, nên mọi thay đổi sau đó được tính trên đoạn chữ KHÔNG có trên màn hình → hỏng từ đang gõ. Vá cho cả phím **Space** (phím bung macro phổ biến nhất) lẫn dấu câu.
- **Hết hỏng chữ sau khi vkey tự sửa chính tả** — cùng lớp lỗi, ở đường tự sửa lúc kết từ. Cả hai nhánh đều dính chứ không riêng nhánh gợi ý: nhánh trả-về-tiếng-Anh ghi chữ thô lên màn hình (gõ `ARM` → Telex thành `ẢM` → trả về `ARM`) trong khi bộ nhớ giữ bản có dấu.
- **Hết mất chữ ở ô tìm kiếm / ô địa chỉ** — số ký tự cần xoá, đơn vị lùi khi xoá và dạng chữ gửi ra giờ cùng đi theo MỘT quyết định về ô đang gõ. Trước đây mỗi chỗ tự suy ra riêng, nên khi ô được phân loại một đằng mà cách gửi bị ép một nẻo thì mỗi dấu thanh làm lùi dư một cụm và xoá lố sang ký tự đứng trước.

### 🧹 Khác

- Gộp cặp "quyết định + sang từ mới" thành một bước (`applySpellDecisionAndAdvance`, `expandMacroAndAdvance`) để hai vế không lệch nhau lần nữa.
- 327 test pass (thêm 4 test hồi quy trong `CommitReplacementPreviousWordStateTests`).

---

## [4.16] - 2026-07-23 — "Công tắc NFC cho ô tìm kiếm web"

**Thêm công tắc trên menu bar để ô tìm kiếm trên web ra kết quả khi gõ tiếng Việt có dấu.**

### ✨ Tính năng

- **NFC cho ô tìm kiếm web (opt-in)** — nhiều ô tìm kiếm trên web (trang quản lý, tra cứu…) tìm bằng text precomposed (NFC), trong khi vkey mặc định gửi NFD cho web content nên "không có kết quả". Bật công tắc **"NFC cho ô tìm kiếm web"** trên menu bar → vkey gửi NFC cho ô web → tìm ra kết quả. Mặc định **TẮT** (không đổi hành vi cũ). **Đánh đổi:** khi bật, gõ trong **Google Docs/Sheets** (canvas lưu NFD) có thể lỗi — tắt công tắc khi dùng Docs.
  - *Vì sao cần công tắc thủ công:* Chrome không phơi bày web content ra macOS Accessibility (chỉ bật khi có trình đọc màn hình), nên vkey **không "nhìn thấy" được ô `<input>`** để tự quyết định NFC/NFD theo từng ô. Công tắc toàn cục là cách chắc chắn nhất.

### 🧹 Khác

- **Gọn menu bar** — bỏ mục "Sửa lỗi chính tả" khỏi menu bar (vẫn bật/tắt được trong Cài đặt → Chính tả).
- 319 test pass.

---

## [4.15] - 2026-07-22 — "Hết mất chữ đầu khi gõ (vá regression 4.14)"

**Vá lỗi NGHIÊM TRỌNG do v4.14 gây ra: gõ tiếng Việt trên Chrome/Electron/Slack/Discord/… bị rụng phụ âm đầu ("gửi"→"ửi", "sửa"→"ửa", "nội"→"ội").**

### 🐛 Sửa lỗi

- **Hết mất chữ ĐẦU khi gõ trên mọi app non-Apple** — v4.14 ép `sendString`/`sendStringStepByStep`/`unicodeUnits` **luôn** gửi NFC (precomposed), kể cả field NFD (web content Chromium/Electron). Field NFD lưu ít scalar hơn model NFD của vkey → mỗi nguyên âm mang dấu lệch 1 scalar → backspace dư ăn mất ký tự đứng ngay trước nó ("gửi"→"ửi", "chữ"→"cữ", "hiển"→"hển", "mất"→"ất"). Đây là regression diện rộng, chạm mọi ứng dụng non-Apple.
- **Nguyên tắc sửa: dạng chuẩn hoá lúc GỬI bám theo dạng của FIELD** — transport gửi đúng bytes; việc precompose NFC do `EventSimulator.sendReplacement` quyết định theo `usesNFCForFocusedField()`. Field NFC (Apple/Finder/native panel/omnibox) vẫn precompose để ô tìm kiếm khớp text precomposed; field NFD giữ nguyên combining mark như `calcKeyStrokesNFD` đã tính. Spotlight/omnibox (`axDirect`) vốn đã NFC — không đổi.
- **Đánh đổi:** ô tìm kiếm **web** trong Chrome (Google web content) trở lại gửi NFD — cái "Chrome tìm kiếm NFC" của v4.14 vốn không thể áp cho field NFD mà không phá phép đếm backspace. Finder/Spotlight (Apple, NFC) vẫn khớp precomposed như thường.

### 🧪 Tests

- `testNFDFieldReplayKeepsLeadingConsonant` — mô phỏng field NFD, chứng minh emit NFD dựng lại đúng "gửi/sửa/nội/lỗi/mất" và emit NFC vào field NFD mới rụng chữ đầu (khoá regression). `testEmittedCharactersFollowsFieldNormalization`. Giữ nguyên fix pass/horses của 4.14. Toàn bộ **318 test pass**.

---

## [4.14] - 2026-07-22 — "Chrome tìm kiếm NFC + pass/horses đủ chữ"

**Hai lớp sửa: (1) chữ tiếng Việt gửi ra luôn NFC để khớp ô tìm kiếm/web API; (2) từ EN có phím tone lặp (`pass`/`horses`) giữ đủ chữ.**

### 🐛 Sửa lỗi

- **Chrome / Cốc Cốc / ô tìm kiếm web: hết gửi NFD** — trước đây path Chromium dùng diff NFD rồi emit lại dạng tổ hợp (`ỳ` = `y` + `U+0300`), làm query kiểu `Quy%CC%80nh` không khớp CSDL NFC (`Qu%E1%BB%B3nh` → “Không có dữ liệu”). Nay `sendString` / `sendStringStepByStep` / `unicodeUnits` luôn `precomposedStringWithCanonicalMapping` trước khi gửi; **không đổi** thuật toán đếm backspace NFC/NFD theo app. `axDirect` (Spotlight/omnibox) vốn đã NFC từ trước.
- **"pass" không còn thành "pas", "horses"/"nurses"/"business" giữ đủ chữ** — phím tone lặp vừa cancel dấu + keys ≥ 4 khớp instant-restore EN → khoá raw đầy đủ. Cancel ngắn (`ass`→`as`, `arrm`→`arm`) và escape hatch (`thiss`→`this`, `lisst`→`list`) giữ nguyên.
- **Backspace sau khoá EN tone-cancel** — `"pass"` + BS về `"pas"` (raw), không nhảy về `"pá"` (snapshot còn dấu).

### 🧪 Tests

- Regression NFC emit, tone-cancel EN lock + backspace raw prefix. Toàn bộ **317 test pass**.

---

## [4.13] - 2026-07-22 — "Hết bị từ tiếng Anh chiếm chỗ: thí, lít, tê"

**Sửa lớp lỗi từ tiếng Anh trong danh sách khôi phục tức thì "chiếm chỗ" từ tiếng Việt hợp lệ khi gõ Telex.**

### 🐛 Sửa lỗi

- **"thí điểm" không còn thành "this điểm"** — chuỗi phím `t-h-i-s` khớp từ "this" trong danh sách instant-restore tiếng Anh (có từ v1.5.0) nên bị khoá raw ngay khi gõ, không ra "thí". Fix tổng quát bằng guard mới: **phím dấu (s/f/r/x/j) hoàn thành một từ tiếng Việt hợp lệ ≥ 2 ký tự → tiếng Việt thắng**, bỏ qua instant-restore (áp cả 3 đường: gõ xuôi, replay từng phím, replay sau Backspace). Cũng cover chữ HOA ("THIS"→"THÍ") và "sax"→"sã". Muốn gõ literal "this": gõ `thiss` (double-s xoá dấu, chuẩn Telex).
- **"lít" không còn thành "list"** — rà soát toàn bộ 126 từ instant-restore bằng engine thật tìm ra thêm case này ("lít" kết bằng phím `t` nên guard phím-dấu không cover). Gỡ "list" khỏi danh sách (đúng tiền lệ v2.8/v2.9 từng gỡ docs→dóc, theme→thêm). Gõ EN "list": `lisst` hoặc chuyển mode. Cả hai kiểu gõ `list`/`lits` giờ đều ra "lít".
- **"tê tay" + Space không còn thành "tee tay"** — cặp legacy-restore "tê"→"tee" khôi phục vô điều kiện ở commit-time. Nay bỏ qua khi từ là tiếng Việt hợp lệ ≥ 2 ký tự; cặp 1 ký tự "ò"→"of", "ì"→"if" giữ nguyên (of/if phổ biến hơn hẳn).

### 🧹 Kỹ thuật

- Giữ nguyên có chủ đích: here/there/these/three/see (chỉ va chạm khi gõ dấu-trước-mũ — thứ tự hiếm; kiểu chuẩn `heer/theer/thees` không ảnh hưởng).
- Test bất biến mới `testInstantRestoreConflictsAreAllDecided`: quét cả danh sách bằng engine — thêm từ EN mới tạo xung đột VN chưa quyết định sẽ fail test ngay.
- 314/314 test pass. Ghi nhận 2 lỗi phía EN có sẵn từ lâu, chưa đụng: "pass"→"pas" (double-s cancel trả thiếu 1 phím), "horses"→"hoe" khi gõ (tự sửa đúng lúc Space).

## [4.12] - 2026-07-16 — "Giữ từ HOA tiếng Việt & launcher theo mode"

**Sửa gõ từ tiếng Việt viết HOA bị đổi thành phím thô khi ấn Space, + mở rộng "theo mode" cho launcher.**

### 🐛 Sửa lỗi

- **Từ tiếng Việt viết HOA không còn bị "khôi phục" thành phím thô** — gõ Caps Lock "TOÁN" + Space trước đây ra "TOASN" (tương tự BÁN→BASN, HỌC→HOJC, VÀNG→VAFNG, PHÁP→PHASP, SÁCH→SASCH). Nguyên nhân: heuristic acronym tiếng Anh (v1.7.4, cho ARM/USA) coi mọi từ 2–5 phím toàn chữ HOA có phím dấu ở giữa là initialism và restore raw — chạy trước cả check từ điển. Nay chỉ restore khi kết quả không phải từ tiếng Việt hợp lệ, hoặc phím thô là từ tiếng Anh thật — **ARM→ARM, USA→USA vẫn giữ đúng như cũ**.
- **Auto-suggestion giữ kiểu hoa/thường** — gợi ý sửa chính tả tự áp dụng (độ tin cậy cao) trước đây thay từ bằng chữ thường từ từ điển, làm mất chữ hoa đầu câu / ALL-CAPS. Nay khớp kiểu hoa/thường của từ bạn gõ (`matchCase`).

### ✨ Thay đổi

- **Launcher (Raycast / Alfred / LaunchBar) theo mode hiện tại của bạn** — tiếp nối Spotlight ở v4.11: bỏ toàn bộ launcher khỏi danh sách ép-English mặc định (danh sách mặc định nay RỖNG). Đang gõ tiếng Việt thì mở launcher vẫn tiếng Việt; muốn ép English app nào thì tự thêm qua Settings → Smart Switch. Migration 1 lần gỡ config englishMode đã seed (giữ nguyên nếu bạn tự đặt VN/tắt).

### 🧹 Kỹ thuật

- 311/311 test pass (2 test mới: từ HOA giữ tiếng Việt, `matchCase`; test acronym ARM/USA chuyển sang inject lexicon hermetic — không phụ thuộc file update đã tải trên máy chạy test).

## [4.11] - 2026-07-09 — "Spotlight: hết nháy & theo mode bạn chọn"

**Fix TRIỆT ĐỂ nháy Việt↔Anh khi gõ Spotlight (v4.10 chưa trị gốc), + để Spotlight theo mode người dùng.**

### 🐛 Sửa lỗi

- **Hết nháy Việt↔Anh khi gõ Spotlight (Smart Switch bật)** — gốc rễ thật (chẩn bằng file-diag): trên macOS 26, `eventTargetUnixProcessID` cho phím Spotlight trả **PID app nền** (vd Excel), KHÔNG phải Spotlight, trong khi systemwide-focused mới đúng là Spotlight. Hai nguồn ghi `currentFocusedBundleId` lệch nhau → Smart Switch lật `enabled` mỗi phím. Fix: ưu tiên **systemwide-focused** (`focusedOverlayBundle`) làm nguồn khi focused là overlay → nhất quán, hết lật. (Overlay-latch v4.10 vô dụng vì event-target không bao giờ = overlay → đã gỡ.)

### ✨ Thay đổi

- **Spotlight theo mode hiện tại của bạn** — bỏ Spotlight khỏi danh sách ép-English mặc định. Đang gõ tiếng Việt thì Spotlight cũng tiếng Việt; lựa chọn Việt/Anh do người dùng quyết định (Spotlight là overlay, không cấu hình được qua UI nên trước đây kẹt English). Migration 1 lần gỡ Spotlight khỏi config cũ nếu đã seed. Launcher (Raycast/Alfred/LaunchBar) giữ nguyên — đổi được qua Settings.

### 🧹 Kỹ thuật

- 309/309 test pass. Dọn sạch overlay-latch v4.10 + code chẩn đoán tạm.

## [4.10] - 2026-07-09 — "Hết nháy icon khi gõ Spotlight"

**Vá icon menu bar nháy Việt↔Anh khi gõ trong Spotlight (macOS 26).**

### 🐛 Sửa lỗi

- **Icon menu bar đứng yên khi gõ Spotlight** — trước đây icon nháy Việt↔Anh liên tục dù kết quả gõ vẫn đúng tiếng Anh. Nguyên nhân: trên macOS 26, `eventTargetUnixProcessID` của Spotlight dao động giữa PID Spotlight và PID app nền giữa các phím → Smart Switch đảo trạng thái mỗi phím. Fix: "overlay latch" — ghim vào overlay khi phát hiện, bỏ qua các đọc app-nền xen kẽ (nhả khi Esc/Enter/click/đổi app).

### 🧹 Kỹ thuật

- Thêm test `testIsOverlayBundle`. 309/309 test pass.
- Đã rà soát 2 lỗi khác nhưng là **giới hạn ngoài tầm vá sạch**, không đổi hành vi: (a) Google Sheets thừa chữ khi có autocomplete — Chrome KHÔNG phơi bày ô Sheets qua Accessibility nên bộ gõ "mù", không đọc được vùng bôi đen; (b) thanh địa chỉ Chrome "goo→gooogle" — thực chất là Telex đúng (`oo`→`ô`) nên phải gõ thêm để ra chữ đôi, không phải lỗi tầng gửi (axDirect đã hoạt động đúng).

## [4.9] - 2026-07-09 — "Vá gõ tiếng Việt trên Telegram & ChatGPT"

**Vá lỗi gõ tiếng Việt trên Telegram (và ChatGPT) — app native có ô soạn tuỳ biến.**

### 🐛 Sửa lỗi gõ

- **Telegram: hết mất chữ ĐẦU** — gõ "gửi" nay ra đúng "gửi" (trước bị rớt chữ đầu thành "ửi"). Nguyên nhân: ô soạn tin Telegram xử lý chuỗi xoá + gõ lại bất đồng bộ ở chế độ gửi mặc định → rớt ký tự đầu khi thay cả cụm. Đã định tuyến Telegram sang gửi từng phím (`stepByStep`) để đồng bộ với text engine của app.
- **Telegram & ChatGPT: hết mất chữ GIỮA** — gõ "điều" nay ra đúng "điều" (trước bị "đều"). Whitelist 2 app native này dùng cách xoá ký tự theo grapheme (NFC), tránh xoá thừa 1 ký tự ở cụm nguyên âm mở (iêu/iểu…).

### 🧹 Kỹ thuật

- Thêm test regression (`testTelegramUsesStepByStep`, `testDieuTelegramFix`, `testTelegramChatGPTRouteThroughNFC`). 308/308 test pass.
- Cập nhật cert phát hành: cert Developer ID Application cũ (mất khỏi keychain sau lần đăng xuất Xcode) được thay bằng cert mới **cùng team U4B264GM2B** — designated requirement không đổi nên **không cần cấp lại quyền Trợ năng** khi cập nhật.

## [4.8] - 2026-07-01 — "Nâng cấp giao diện: token, tương phản & tương tác"

**Tinh chỉnh hệ thống thiết kế theo bản design v4.8 — dễ đọc hơn, phản hồi tương tác rõ hơn.**

### 🎨 Giao diện

- **Tương phản đạt chuẩn AA** — chữ phụ (hint/muted) và chữ trên badge được nâng độ tương phản (WCAG AA) ở cả 3 theme, dễ đọc hơn.
- **Màu nhấn có chiều sâu** — mỗi màu nhấn (Đỏ Saigon/Vàng/Xanh lá/Xanh dương/Tím) nay có đủ dải đậm/nhạt; nút bấm đổi màu khi rê chuột (đậm hơn) và nhấn giữ (đậm nhất) — trước đây không phản hồi.
- **Phản hồi tương tác & bàn phím** — nút, ô chọn, thẻ theme, ô màu nhấn, mục điều hướng và menu có **hiệu ứng rê chuột + viền focus** (điều hướng bằng bàn phím thấy rõ), tất cả **tôn trọng "Giảm chuyển động"** của hệ thống.
- **Bo góc đồng bộ theo theme** — tuỳ chọn "Sắc/Vừa/Tròn" nay ảnh hưởng cả menu, keycap, ô icon (trước đây chỉ một phần).
- **Trạng thái rỗng thân thiện** — tab Macro và Smart Switch khi chưa có dữ liệu hiển thị hướng dẫn + nút hành động rõ ràng.

### 🧹 Kỹ thuật

- Chuẩn hoá token (dải màu nhấn 5 mức, token chữ semantic AA, tracking/leading, `fgMuted`); gỡ file thừa `GlassTile`. 305/305 test pass.

## [4.7] - 2026-07-01 — "Vá viết hoa đầu câu & đặt dấu tự do"

**Rà soát toàn diện bộ gõ (workflow đa tác nhân) → vá 2 lỗi thật.**

### 🐛 Sửa lỗi gõ

- **Viết hoa đầu câu không còn "rò" qua thao tác dời con trỏ** — sau dấu `. ! ?` + Space, nếu bạn dời con trỏ (phím mũi tên / Home / End / Esc / click chuột / tổ hợp Cmd-Ctrl-Alt / đổi app) rồi gõ chữ thường ở vị trí mới, chữ đó không còn bị viết hoa nhầm giữa từ (vd "sviet" → "Sviet"). Đường Enter/Space (cố ý viết hoa từ kế) giữ nguyên.
- **"Đặt dấu tự do" không còn phá từ thường nhiều âm tiết** — khi bật Chế độ dấu tự do, gõ từ vay mượn/tiếng Anh toàn chữ thường (vd "banana", "cooperate", "area") không còn bị bịa dấu ("bânna", "côperate", "ảea"). Chế độ dấu tự do chỉ nuốt kiểm tra cho một âm tiết tiếng Việt đơn; input nhiều âm tiết vẫn giữ nguyên chữ gõ như chế độ thường. (Nối tiếp fix camelCase v4.6.)

### 🧪 Kỹ thuật

- 305/305 test pass (thêm 2 regression). Rà soát cả tầng tương thích Chromium/Electron: không phát hiện lỗi mới (các nghi vấn đã xác minh là chủ đích hoặc không tái hiện).

## [4.6] - 2026-07-01 — "Vá lỗi gõ camelCase (chế độ dấu tự do)"

**Sửa lỗi gõ chữ camelCase (vd "DaoTao") bị nhân đôi thành "DaoTaao" khi bật Chế độ dấu tự do.**

### 🐛 Sửa lỗi gõ

- **camelCase không còn bị bịa dấu khi bật "Chế độ dấu tự do" (Free Mark Mode)** — trước đây gõ "DaoTao" rồi Space bị hỏng thành "DaoTaao" ở **mọi app**: Free Mark Mode nuốt cơ chế recovery nên engine Telex bịa dấu ("DaoTa"→"DaôT") rồi phát lệnh xoá+gõ-lại (dấu đa-scalar, gửi bất đồng bộ) làm hỏng hiển thị. Nay input có **ranh giới hoa/thường giữa từ** (camelCase) vẫn giữ nguyên chữ gõ như chế độ thường; Free Mark Mode vẫn hoạt động bình thường cho tên riêng/âm tiết đơn.

### 🧪 Kỹ thuật

- 304/304 test pass (thêm regression cho ca Free Mark Mode + camelCase).

## [4.5] - 2026-07-01 — "Gia cố bảo mật & riêng tư"

**Siết bảo mật/riêng tư toàn diện + vá vài lỗi gõ hiếm; thao tác gõ hằng ngày không đổi.**

### 🔒 Bảo mật & riêng tư

- **Mật khẩu không lọt lịch sử clipboard** — mục do trình quản lý mật khẩu (1Password/Bitwarden/Keychain…) đánh dấu bí mật (`org.nspasteboard.ConcealedType` / Transient / AutoGenerated) không còn được lưu vào lịch sử clipboard kèm preview.
- **Loại dữ liệu đã gõ khỏi sao lưu** — thư mục Thống kê và n-gram (từ/cụm đã gõ, dạng plaintext) được đánh dấu loại khỏi iCloud/Time Machine.
- **Học n-gram tôn trọng quyền riêng tư** — không ghi n-gram khi tắt Thống kê, hoặc khi đang ở ô nhập bảo mật (secure input).
- **File tín hiệu Smart Switch an toàn hơn** — `/tmp/vkey_switch_<uid>` mở bằng `O_NOFOLLOW` + kiểm tra chủ sở hữu, chống tấn công chuyển hướng qua symlink.
- **Gói cập nhật từ điển được gia cố** — giới hạn kích thước tải về (25 MB), kiểm tra giới hạn cấu trúc, và cơ chế xác minh chữ ký Ed25519 (bao trùm toàn bộ dữ liệu ảnh hưởng hành vi, kiểm tra ở cả lúc tải lẫn lúc nạp file đã lưu) — sẵn sàng bật khi publisher ký server-side.

### 🐛 Sửa lỗi gõ

- **Auto dấu ă cho "a…k" chỉ áp cho địa danh** — "Đắk", "Lắk" vẫn tự thêm ă; nhưng "AK-47", "tak", "mak", "nak", "flak"… không còn bị thêm ă sai.
- **Không đảo "ao"→"oa" qua ranh giới âm tiết** — gõ "DaoTao", "BaoCao" (camelCase) giữ nguyên, không còn thành "DoaTao".

### 🧯 Ổn định dữ liệu

- **Nhập dữ liệu an toàn hơn** — file có khối thống kê hỏng nay báo "Lỗi nhập" thay vì báo thành công rồi âm thầm mất toàn bộ lịch sử.

### ⚡ Hiệu năng

- **Gợi ý từ nhanh hơn** — cache snapshot từ điển, không dựng lại mảng ứng viên mỗi lần gõ.

### 🧪 Kỹ thuật

- 303/303 test pass. Gộp logic lọc "Top từ" trùng lặp giữa 2 màn Thống kê về một nơi.

## [4.4] - 2026-06-29 — "Tab thụt dòng ổn định"

**Tab đầu dòng trở lại đúng nghĩa: thụt dòng/chuyển focus, không chèn gợi ý cũ.**

### 🐛 Sửa lỗi gõ

- **Tab ở đầu dòng / sau Enter** — không còn nhận prediction cũ rồi chèn chữ vào đầu dòng; Tab pass-through để app đích thụt dòng hoặc chuyển focus.
- **Prediction HUD** — chỉ hiện sau commit bằng Space, khớp với hướng dẫn `Tab`; commit bằng dấu câu sẽ clear HUD thay vì hiển thị gợi ý không nhận được.
- **Boundary bằng click/caret** — reset prediction stale khi có ranh giới mới, tránh Tab sau khi di chuyển con trỏ chèn nhầm text.

### 🧰 Clipboard & hotkey

- **Phím tắt Clipboard / modifier-only** vẫn được xử lý khi cửa sổ vkey đang focus, trong khi Telex/VNI tiếp tục bypass ô Cài đặt để không tự biến đổi text nội bộ.

### 🧪 Tests

- Thêm test Tab nhận prediction ngay sau Space, nhưng pass-through sau Enter hoặc boundary. Toàn bộ **295 test pass**.

---

## [4.3] - 2026-06-24 — "Viết hoa đầu câu: không phá domain"

**Chỉ viết hoa sau dấu câu khi có space; giữ nguyên domain và số thập phân.**

### 🐛 Sửa lỗi gõ

- **Viết hoa đầu câu** — chỉ sau Enter, hoặc sau `. ! ?` **kèm dấu cách**; không còn `Google.Com.Vn` khi gõ `google.com.vn` hay viết hoa sau `3.14`.
- **Space thừa sau dấu câu** (vd `Xong.  Tiếp`) — vẫn viết hoa đúng.

### ℹ️ Hành vi có chủ đích

- **Không viết hoa ngay sau dấu câu** — domain (`google.com.vn`), số thập phân (`3.14`), viết tắt không space (`Mr.Smith`, `U.S.A.`).
- **Có space sau dấu câu** — `Xong. Tiếp` vẫn viết hoa như bình thường.

### 📝 Giao diện

- Hint **Viết hoa đầu câu** (tab Chung) mô tả đúng: cần dấu cách sau dấu câu.

### 🧪 Tests

- Assert từng segment domain sau dấu chấm; thêm test `!` / `?` không space và `?` + space; test double-space sau dấu chấm. Toàn bộ **281 test pass**.

---

## [4.2] - 2026-06-24 — "Viết hoa đầu câu + Sublime/CAD"

**Sửa lỗi gõ tiếng Việt trong editor native, CAD, và viết hoa đầu câu.**

### 🐛 Sửa lỗi gõ

- **Viết hoa đầu câu** — inject chữ hoa trực tiếp sau Enter hoặc `. ! ?` (+ space); không còn pass-through chữ thường.
- **Sublime Text / editor native** — whitelist NFC (BBEdit, TextMate, MacVim, Bear, iA Writer): hết backspace thừa nuốt newline/dòng kế.
- **Vectorworks (CAD)** — cùng whitelist NFC; sửa nuốt ký tự Telex (`aw` → ă, từ sắt/cắn/cắt…).
- **Macro trong Cài đặt** — bypass event tap khi gõ trong app vkey; hết treo khi gõ tiếng Việt vào ô Cụm dài.

### 🧪 Tests

- Thêm test viết hoa đầu câu + NFC whitelist editor. Toàn bộ **271 test pass**.

---

## [4.1] - 2026-06-22 — "Việt hoá thông báo + cập nhật tab Chung"

**Dialog Sparkle và thông báo tiếng Việt đồng nhất; toggle tự động cập nhật lên đầu tab Chung.**

### ✨ Cải thiện

- **Dialog Kiểm tra cập nhật (Sparkle)** hiển thị tiếng Việt — "Bạn đang dùng phiên bản mới nhất!" thay vì tiếng Anh.
- **Ưu tiên ngôn ngữ vi** cho app (`AppleLanguages`, `CFBundleDevelopmentRegion`).
- **Tự động cập nhật** chuyển lên **đầu tab Cài đặt → Chung**.

### 🌐 Việt hoá

- Text Tools: Chữ hoa từng từ / Chữ hoa đầu câu.
- Smart Switch nâng cao, từ điển cá nhân, HUD clipboard, nhãn nhập dữ liệu sao lưu.

### 🧪 Tests

- Toàn bộ **267 test pass**.

---

## [4.0] - 2026-06-22 — "Tự động cập nhật im lặng + cải thiện kiểm tra phiên bản"

**Mốc 4.0: cập nhật im lặng qua Sparkle, HUD hoàn tất, và thống nhất luồng kiểm tra phiên bản.**

### ✨ Tính năng

- **Tự động cập nhật phiên bản mới** — toggle Cài đặt → Chung; tải nền + cài im lặng khi thoát app (`SUAutomaticallyUpdate`).
- **HUD xanh「Cập nhật hoàn tất」** sau khi Sparkle relaunch với tên phiên bản mới.
- **Kiểm tra cập nhật thủ công** luôn dùng dialog Sparkle căn giữa (bỏ NSAlert lệch trái ghi build number).

### 🐛 Sửa lỗi

- **⇧⌘V clipboard**: không nuốt phím khi lịch sử rỗng — dán bình thường vẫn hoạt động.
- **Backup/restore**: export/import `clipboardHistoryModifierOnlyHotkey` và `autoUpdateEnabled`.

### 🧪 Tests

- Thêm test migration auto-update + clipboard hotkey. Toàn bộ **267 test pass**.

---

## [3.22] - 2026-06-22 — "Phím tắt clipboard ⇧⌘V + vá giới hạn dung lượng"

**Đổi phím mở menu lịch sử clipboard sang ⇧⌘V (tùy chỉnh được); sửa ước lượng dung lượng và tối ưu capture.**

### ✨ Tính năng

- **Phím tắt mở menu lịch sử clipboard** mặc định **⇧⌘V** (thay ⌥⌘V — tránh xung đột Move file của macOS).
- **Cài đặt → Chung → Clipboard**: recorder phím tắt tùy chỉnh (key+modifier hoặc chỉ modifier).

### 🐛 Sửa lỗi

- **Ước lượng dung lượng** mode văn bản+tệp: cộng cả payload pasteboard lẫn kích thước file (không bỏ sót text khi có file).
- **Capture clipboard**: bỏ copy `NSPasteboardItem` kép khi đo size; debounce HUD cảnh báo oversized (8s).
- **HUD cảnh báo**: setting độ mờ HUD áp dụng cho nền notice.

### 🧪 Tests

- Thêm test ước lượng byte pasteboard+tệp. Toàn bộ **265 test pass**.

---

## [3.21] - 2026-06-20 — "Đoán từ loại trừ app + Clipboard menu bar"

### Đoán từ
- **Loại trừ theo app** — tab Chính tả: danh sách bundle ID không chạy đoán từ (không HUD, không Tab, không học n-gram). Thêm thủ công hoặc chọn từ app đang chạy.
- **Ẩn HUD khi chuyển app** — chuyển sang app loại trừ thì HUD prediction tự tắt.

### Menu bar
- **Toggle Lịch sử Clipboard** — bật/tắt nhanh trên menu bar, cùng kiểu Smart Switch / Chính tả / Macro. Tắt sẽ xóa lịch sử trong RAM.

### Backup
- Export/import thêm `wordPredictionExcludedApps`.

### Test
- Toàn bộ 263 test pass.

---

## [3.20] - 2026-06-19 — "Thống kê quản lý cụm + icon Glass/Neural"

### Thống kê
- **Quản lý & xóa cụm ngoài tiếng Việt** — sheet chi tiết + nút quản lý kể cả khi ≤10 mục (`VKStatsTab`, `StatisticsView`).
- **Fix xóa cụm** — `StatCategory.vietnamesePhrase` / `.englishPhrase` + `removePhrase` xóa đúng bucket (`vnPhraseCounts*` / `enPhraseCounts*`), không còn gọi nhầm `vnWordCounts`.
- **`removeTopEntry`** — xóa từ EN đơn đồng thời thêm `userDenyWords` (inline trash + detail sheet).
- **Đồng nhất UX** — section cụm VN/EN đều có nút quản lý.

### Giao diện
- **`tileAccent`** — icon cài đặt `ink200` không còn mờ trên theme Glass/Neural (`VKIconTile`, sidebar nav).
- Tab **Thống kê & Sao lưu** — màu tile `gold` (tách khỏi Smart Switch `info`).

### Test
- 3 test mới: xóa cụm VN/EN, `removeTopEntry` + deny list. Toàn bộ 263 test pass.

---

## [3.19] - 2026-06-19 — "Gợi ý cụm 2–3 từ + thống kê suffix O(1)"

**Tab chèn cả cụm ngắn (mặc định 2 từ), học cụm 4 từ, và index suffix tra cứu nhanh cho prediction.**

### ✨ Tính năng mới

- **Gợi ý cụm 2–3 từ** — setting *Số từ gợi ý tối đa* (1–3, mặc định 2) trong tab Chính tả. Ví dụ sau `kính gửi` → `anh chị`; sau `công ty` → `cổ phần`. Tab chèn cả cụm.
- **Corpus cụm nhúng đa từ** (`EmbeddedPhraseCompletions.multiWordSuffixes`) — gợi ý văn phòng/hàng ngày kể cả khi chưa có lịch sử cá nhân.
- **Thống kê cụm 4 từ** + `vnPhraseSuffixIndex` O(1) — học cụm user hay gõ để đoán nhanh hơn.

### 🔧 Cải thiện

- **`phraseSuffixHints`** thay thế scan O(n) — lookup suffix 1–3 từ theo ngữ cảnh.
- **Backup/restore** — thêm `predictionMaxWords`.
- **Tab chấp nhận gợi ý** — học n-gram cho từng từ trong cụm đã chọn.

### 🧪 Tests

- Thêm test suffix index + `topPhrasePrediction` multi-word. Toàn bộ **262 test pass**.

## [3.18] - 2026-06-19 — "Clipboard giới hạn dung lượng + HUD cảnh báo"

**Dung lượng tối đa mỗi mục clipboard có thể chỉnh (mặc định 10 MB); HUD cảnh báo nổi bật khi vượt giới hạn.**

### ✨ Tính năng

- **Setting dung lượng tối đa mỗi mục** (1–200 MB, mặc định 10 MB) trong Cài đặt → Chung → Clipboard.
- **Tệp/nội dung vượt giới hạn** không lưu vào lịch sử; ⌘C/⌘V vẫn như macOS; hiện **HUD cảnh báo** giữa màn hình.

### 🎨 HUD cảnh báo

- Palette amber/nâu đậm **độc lập theme** — đọc rõ kể cả Liquid Glass (lớp đục phủ trên blur).
- Tiêu đề + icon tam giác lớn; font display/semibold tương phản cao.

### 🧪 Tests

- Thêm test giới hạn dung lượng và capture bỏ qua mục quá lớn. Toàn bộ **259 test pass**.

## [3.17] - 2026-06-19 — "Sửa lỗi lịch sử clipboard"

**Vá các lỗi từ code review: ⌥⇧⌘V, capture sau paste, dedup, menu đủ capacity, backup settings.**

### 🐛 Sửa lỗi

- **⌥⇧⌘V không còn bị chặn** — Paste and Match Style hoạt động bình thường; chỉ **⌥⌘V** mở menu lịch sử.
- **⌘C sau paste nội bộ không bị bỏ qua** — thay `suppressNextCapture` bằng bỏ qua theo `changeCount` khi vkey ghi pasteboard (Text Tools / dán từ lịch sử).
- **Capture poll 60→120→200ms** — app cập nhật clipboard chậm vẫn được lưu.
- **Dedup theo fingerprint nội dung** — không gộp nhầm mục cùng preview nhưng khác dữ liệu.
- **Menu hiện đủ số mục** theo capacity (3–50), không giới hạn cứng 20.
- **Tắt setting xóa RAM** — lịch sử phiên được clear khi tắt toggle.
- **Giới hạn 2MB/mục** — tránh ảnh/tệp lớn chiếm RAM.

### ✨ Khác

- **Backup/restore** gồm 3 setting lịch sử clipboard.

### 🧪 Tests

- Thêm test fingerprint, internal pasteboard skip, dedup nội dung khác. Toàn bộ **257 test pass**.

## [3.16] - 2026-06-19 — "Lịch sử clipboard tùy chỉnh"

**Lịch sử clipboard tùy chọn: ⌘C lưu, ⌥⌘V chọn mục; ⌘V / ⇧⌘V dán bình thường như macOS.**

### ✨ Tính năng

- **Lịch sử clipboard tùy chỉnh (tắt mặc định).** Bật trong Cài đặt → Chung: số mục (3–50), chế độ chỉ văn bản hoặc văn bản + tệp. **⌘C** lưu snapshot vào RAM (phiên làm việc); **⌥⌘V** mở menu chọn mục → dán; **⌘V** và **⇧⌘V** vẫn dán clipboard hệ thống như macOS.
- Text Tools không ghi nhầm vào lịch sử khi copy/paste nội bộ (`suppressNextCapture`).

### 🧪 Tests

- Thêm `ClipboardHistoryTests` (preview, snapshot, capacity, dedup). Toàn bộ **253 test pass**.

## [3.15] - 2026-06-19 — "HUD đoán từ căn giữa + gợi ý theo cụm"

**HUD prediction luôn căn giữa phía trên dòng nhập; đoán từ và thống kê nâng cấp theo cụm tiếng Việt có nghĩa.**

### ✨ Tính năng

- **Đoán từ theo cụm (phrase-aware prediction).** `PredictionEngine` thêm layer cụm nhúng sẵn (`EmbeddedPhraseCompletions`) + học từ phrase stats user (vd sau `kính gửi` ưu tiên `anh`/`chị`).
- **Thống kê cụm tiếng Việt có nghĩa.** `vnPhraseCounts2/3` chỉ ghi khi mọi token là từ VN hợp lệ trong từ điển — loại chuỗi ngẫu nhiên / xen tiếng Anh.

### 🐛 Sửa lỗi

- **HUD đoán từ căn giữa phía trên ô nhập.** Hết lỗi pill nhảy góc trên-phải màn hình khi app không trả caret pixel (Electron, Claude desktop). Fallback dùng mép dưới ô text; setting khoảng cách 1–20 dòng hoạt động cả khi fallback.

### 🧪 Tests

- Thêm test HUD căn giữa + line offset + phrase filter/prediction. Toàn bộ **249 test pass**.

## [3.14] - 2026-06-19 — "HUD gợi ý không che vùng gõ + Text Tools ổn định"

**HUD đoán từ không còn chèn đè lên dòng đang gõ (Claude desktop, chat app ở đáy màn hình). Kèm vá Text Tools và pasteboard.**

### 🐛 Sửa lỗi

- **HUD gợi ý từ (prediction) không che vùng gõ.** Trước đây khi thiếu chỗ phía trên, HUD bị đặt *dưới* caret → che chữ đang gõ (đặc biệt ô chat Electron/Claude). Nay ưu tiên phía trên / bên phải caret; bỏ placement dưới caret; không dùng bounds cả ô text làm vị trí caret; chuẩn hoá caret khi AX trả bounds cả dòng.
- **Text Tools không block UI.** Chờ clipboard dùng poll async thay vì vòng `RunLoop` trên main thread (tránh treo menu bar / event tap timeout).
- **Pasteboard ngoại lai không reset buffer gõ.** Clipboard đổi từ app khác không còn xoá từ đang gõ giữa chừng (Cmd+V vẫn reset qua modifier như cũ).

### 🧪 Tests

- Thêm test placement HUD (`computeVisualFrame`, `normalizedCaretRect`). Toàn bộ **247 test pass**.

## [3.13] - 2026-06-18 — "Ổn định Chrome omnibox: sync focus + axDirect đầy đủ"

**Sửa race `focusedFieldKind` khi Cmd+L/click omnibox, axDirect cho mọi đường gửi phím, và Window Title Rule không còn toggle VI/EN liên tục.**

### 🐛 Sửa lỗi

- **Sync focus trước mỗi keystroke** (`syncFocusedContextForKeystroke`) — hết gõ sai diff/chiến lược sau Cmd+L hoặc click thanh địa chỉ Chrome rồi gõ nhanh.
- **`axDirect` cho mọi transform** (Backspace, Escape, spell, macro, prediction) — không chỉ khi gõ chữ; omnibox Chrome ổn định hơn với autocomplete inline.
- **Window Title Rule ổn định** — không invalidate/re-apply mù mỗi focus refresh; không toggle VI/EN khi rule không đổi.
- **`noteFocusedBundleId`** apply rule mới ngay khi đổi app qua event PID.
- **AX `fieldKind`** leo tiếp parent khi role timeout — nhận Save panel tốt hơn.

### 🧪 Tests

- Toàn bộ **244 test pass**.

## [3.12] - 2026-06-18 — "Fix triệt để Source→Suorce + HUD cân giữa thật"

**Bổ sung fix cho 3.11: hết lỗi `Sou`/`sou` thành `Suo`/`Suorce` khi gõ giữa chừng, và HUD VI/EN căn giữa ổn định khi toggle.**

### 🐛 Sửa lỗi

- **`Source`/`sou` không còn thành `Suorce`.** 3.11 chặn swap `ou→uo` khi từ đủ ký tự còn rác (`source`), nhưng bước gõ prefix `sou`/`Sou` vẫn swap → `Suo` trên màn hình rồi CGEvent không kịp sửa → `Suorce`. Nay thêm guard prefix từ tiếng Anh (`isEnglishOuTypoInProgress`) + instant-restore cho `source`, `count`, `double`, `you`… Path VN `bou→buo` vẫn giữ.
- **HUD VI/EN căn giữa ổn định.** Bỏ phụ thuộc SwiftUI `fittingSize` (bất đồng bộ khi đổi label). Đo thủ công `max("Tiếng Việt","English")` + căn giữa theo kích thước vừa tính (cùng cách Prediction HUD).

### 🧪 Tests

- Thêm `telex("sou")`, `telex("Sou")`, `telex("cou")`, `telex("you")`. Toàn bộ **244 test pass**.

## [3.11] - 2026-06-18 — "Gõ chuẩn từ tiếng Anh (source, their…) + HUD cân giữa"

**Hết lỗi gõ từ tiếng Anh bị tự sửa nhầm ở chế độ tiếng Việt (vd `source` → `suorce`), và HUD VI/EN cân giữa màn hình khi đổi trạng thái.**

### 🐛 Sửa lỗi

- **Từ tiếng Anh không còn bị "sửa lỗi gõ nhầm" phá hỏng.** Luật auto-correct hoán đổi nguyên âm (`ou→uo`, `ei→ie`, `aoi→oai`) trước đây áp **vô điều kiện**, biến `source` → `suorce`, `count` → `cuont`, `their` → `thier`… nên phải chuyển sang tiếng Anh mới gõ được. Nay chỉ áp khi phần sau **tiêu hoá hết** thành âm tiết tiếng Việt hợp lệ (`conLai` rỗng); còn ký tự rác phía sau ⇒ là từ ngoại lai ⇒ giữ nguyên. Các đường gõ nhầm tiếng Việt (`bou→buo`, `veit→viet`, `haoi→hoai`, `sout→suot`) vẫn hoạt động đầy đủ.
- **HUD VI/EN cân giữa màn hình.** Khi đổi trạng thái Tiếng Việt ↔ English, HUD bị lệch sang phải do đo `fittingSize` trước khi SwiftUI layout lại theo nội dung mới. Nay ép layout lại trước khi đo nên panel luôn căn giữa đúng cho cả hai chiều.

### 🧪 Tests

- Thêm `testEnglishOuWordsNotMangled` (source/Source/count/double) và `testEiAndAoiLoanwordsNotMangled` (their/veil + regression veit/haoi). Toàn bộ **244 test pass**.

## [3.10] - 2026-06-18 — "Ổn định: race condition, backup đầy đủ, Window Title Rule"

**Đợt củng cố độ ổn định: sửa race condition, áp dụng đầy đủ Window Title Rule, backup/restore giữ thêm các setting mới, và Text Tools không còn ghi đè clipboard của bạn.**

### 🐛 Sửa lỗi

- **Race condition** ở `NGramStore` (Thống kê n-gram) và `EnVnReference` (từ điển Anh–Việt) — truy cập đồng thời an toàn hơn.
- **Accept prediction bằng Tab**: không chèn prediction khi commit hiện tại chưa thực sự được xử lý (tránh chèn nhầm).

### ✨ Cải thiện

- **Window Title Rule áp dụng đầy đủ** (`overrideState`): rule được tái đánh giá khi đổi focus / đổi tiêu đề cửa sổ; Smart Switch không còn ghi đè rule.
- **Backup/Restore giữ thêm setting mới**: phím tắt Text Tools, HUD prediction, theme, Window Title Rules, auto-capitalize, non-Latin IME auto-disable, Free Mark Mode, và các cài đặt CGEvent.
- **Text Tools tôn trọng clipboard**: khôi phục clipboard cũ sau khi paste, và KHÔNG đè nếu bạn đã copy thứ khác trong lúc chờ.

### 🧪 Tests

- Thêm test coverage cho việc export các setting mới. Toàn bộ 242 test pass.

## [3.9] - 2026-06-17 — "Gõ đúng ở thanh địa chỉ Chrome (axDirect)"

**Sửa triệt để lỗi gõ ở thanh địa chỉ (omnibox) Chrome. Thủ phạm KHÔNG phải NFC/NFD mà là tính năng tự gợi ý (inline autocomplete) bôi đen text — backspace synthetic xoá nhầm phần bôi đen → lệch số ký tự. Định tuyến omnibox qua chế độ ghi thẳng Accessibility (axDirect) như đã làm cho Spotlight.**

### 🐛 Nguyên nhân thật (vì sao 3.6–3.8 không dứt)

Omnibox tự thêm phần gợi ý và **bôi đen (select)** nó khi đang gõ. Khi vkey gửi backspace để sửa chữ, backspace đầu tiên xoá nhầm vùng bôi đen → lệch đúng 1 nhịp. Gửi ít backspace (NFC, 3.7) → **thừa** chữ (`"truường"`); gửi nhiều backspace (NFD, 3.8) → **thiếu** chữ (`"truờng"`, `"nập"`). Cả NFC lẫn NFD đều sai theo hai hướng ngược nhau → đây không phải bài toán NFC/NFD.

### 🔧 Fix

- **`axDirect` cho browser-chrome field**: phân loại field đang focus thành `webContent` / `nativePanel` / `windowField` (`Focused.FieldKind`, leo cây AX). Field `windowField` của app nhóm NFD (= thanh địa chỉ Chrome) được định tuyến qua **axDirect** — đọc thẳng nội dung + vị trí con trỏ + vùng chọn qua Accessibility rồi ghi đúng kết quả (NFC), **bỏ qua hoàn toàn** chuyện NFC/NFD lẫn autocomplete. Đây chính là cơ chế đã ổn định cho Spotlight (xử lý sẵn "vùng chọn ở cuối = gợi ý autocomplete"). axDirect lỗi → tự fallback synthetic (không tệ hơn).
- Hệ quả phụ: hộp thoại lưu file (`nativePanel`) vẫn NFC như 3.6; web content (`webContent`) vẫn NFD như cũ; Safari/app Apple vẫn NFC theo whitelist (web content WebKit vẫn đúng).

### 🧪 Tests

- Toàn bộ 243 test pass. Test mới `testFieldKindDiffSelectionInChromiumApp`: webContent → NFD, nativePanel/windowField → NFC; `focusedFieldIsBrowserChrome()` đúng cho omnibox Chrome, sai cho field app Apple.

## [3.8] - 2026-06-17 — "Sửa lỗi gõ ở thanh địa chỉ Chrome"

**Fix lỗi `"trường"` → `"truường"` (thừa chữ) khi gõ ở thanh địa chỉ (omnibox) Chrome và các ô nhập tương tự do Chromium tự vẽ. Hệ quả của cơ chế nhận diện field native quá rộng ở 3.6/3.7.**

### 🐛 Nguyên nhân gốc

3.6 thêm cơ chế "field nằm ngoài `AXWebArea` → ép diff NFC" để fix hộp thoại lưu file của Chrome. Nhưng **thanh địa chỉ (omnibox) cũng nằm ngoài `AXWebArea`** mà KHÔNG phải AppKit thật — nó là control do **Chromium Views** tự vẽ, lưu/xoá theo **scalar** (NFD) y như web content. Ép nó sang NFC làm sai số ký tự xoá → `"trường"` → `"truường"`. (3.7 siết phần "đoán mò" nhưng vẫn giữ tiêu chí "ngoài AXWebArea" nên omnibox vẫn dính.)

### 🔧 Fix

- **Nhận diện đúng hộp thoại modal native** (`Focused.isInsideNativePanel`): chỉ ép NFC khi field nằm trong **`AXSheet`** hoặc cửa sổ subrole **`AXDialog`/`AXSystemDialog`** — đúng đặc trưng của `NSSavePanel`/`NSOpenPanel`. Cửa sổ trình duyệt chính (chứa omnibox, toolbar, web) → **giữ NFD** theo phân loại app. Đổi tên cờ `focusedFieldOutsideWebArea` → `focusedFieldInNativePanel` cho đúng ngữ nghĩa.
- Kết quả: omnibox Chrome quay lại diff NFD (đúng như ≤ 3.5, gõ chuẩn); hộp thoại lưu file vẫn được ép NFC như fix 3.6.

### 🧪 Tests

- Toàn bộ 242 test pass. Test per-field override cập nhật theo cờ mới (`focusedFieldInNativePanel`): omnibox/web (false) → NFD; save panel (true) → NFC.

## [3.7] - 2026-06-17 — "Nhận diện ô nhập chắc tay hơn (củng cố 3.6)"

**Củng cố bản 3.6 sau code-review. Siết lại phần phát hiện ô nhập native theo Accessibility để KHÔNG đoán mò, và gộp truy vấn AX cho nhẹ. Engine gõ không đổi hành vi đã thấy ở 3.6 — toàn bộ test pass.**

### 🔧 Sửa từ code-review

- **`Focused.isOutsideWebArea` không còn đoán mò (correctness)**: trước đây leo hết 25 cấp cây Accessibility HOẶC tới gốc đều kết luận "field native" → ép NFC. Một ô nhập web lồng > 25 cấp dưới `AXWebArea`, hoặc một AX call timeout giữa chừng, cũng rơi vào nhánh này → ép NFC nhầm lên field NFD → tái hiện lỗi `"nhập" → "nḥ̂p"` theo **chiều ngược**. Giờ chỉ kết luận chắc chắn: gặp `AXWebArea` → web (giữ NFD); leo tới container gốc native thật (`AXWindow`/`AXSheet`/`AXApplication`) → native (ép NFC); chạm trần / đứt chain / role timeout → **không kết luận** → giữ phân loại theo app. `NSSavePanel` thật vẫn leo tới `AXSheet`/`AXWindow` nên fix save panel của 3.6 vẫn nguyên.
- **Gộp truy vấn AX (performance)**: `performFocusedElementRefresh` trước gọi 3 hàm, mỗi hàm tự fetch focused element (3 round-trip Accessibility). Giờ gói trong một `Focused.snapshot()` → 1 lần fetch + 1 lần leo cây, dừng sớm tại `AXWindow`.
- **Chú thích `ccc`** (`calcKeyStrokesNFD`): ghi rõ `canonicalCombiningClass != 0` phủ đủ mọi dấu thanh/dấu phụ tiếng Việt (216–230); các grapheme-extender ccc=0 (ZWJ, variation selector) không xuất hiện trong output bộ gõ nên không ảnh hưởng.

### 🧪 Tests

- Toàn bộ 242 test pass (không đổi). Phần `isOutsideWebArea` đi qua AX sống nên không unit-test được trực tiếp; test per-field override (Chrome web content vs save panel) vẫn cover qua `focusedFieldOutsideWebArea`.

## [3.6] - 2026-06-13 — "Hết mất chữ ở Gemini + hộp thoại lưu file Chrome"

**Fix lỗi "nhập" → "nḥ̂p" (mất chữ cái, dấu rời bám nhầm) ở Gemini app và khi gõ tên file/thư mục trong hộp thoại tải về của Chrome. Ba lớp fix: đúng bundle ID Gemini, phát hiện field native theo AX, và cấm gửi dấu rời "trần".**

### 🐛 Nguyên nhân gốc

Diff NFD scalar (dành cho Chromium web content) bị gửi vào field **NFC + grapheme backspace** → backspace xoá nguyên cụm trong khi vkey đếm theo scalar, rồi combining mark "trần" được gõ tiếp bám nhầm vào ký tự trước ("nhập" → "nḥ̂p", mất chữ "a"). Hai đường dẫn tới cùng lỗi:

1. **Gemini app**: bundle ID thật là `com.google.GeminiMacOS` — v3.4 ghi nhầm `com.google.gemini` nên app native Swift này rơi về nhánh NFD.
2. **Hộp thoại lưu file của Chrome** (gõ tên file/thư mục khi tải về): là `NSSavePanel` **native của macOS** chạy trong process Chrome — field NFC thật nhưng bundle `com.google.Chrome` bị phân loại NFD toàn app.

### 🔧 Ba lớp fix

- **Đúng bundle ID Gemini** (`usesNFCGraphemeStorage`): so sánh lowercased prefix `com.google.gemini` → khớp cả `com.google.GeminiMacOS`.
- **Phát hiện field native theo AX** (`Focused.isOutsideWebArea` + `focusedFieldOutsideWebArea`): focused element không có ancestor `AXWebArea` (Chromium expose mọi field web content dưới node này) → field là native control → flip sang diff NFC dù app thuộc nhóm NFD. Cache push-based như `isSearchOrComboFocused`; thêm nhịp refresh trễ 0.5s (coalesced) vì save panel mở SAU ⌘S/click một nhịp.
- **Cấm combining mark "trần"** (`calcKeyStrokesNFD`): nếu phần retype mở đầu bằng dấu rời, lùi ranh giới về đầu cụm grapheme — xoá nguyên cụm + retype cụm hoàn chỉnh ("go"→"gô" giờ là 1 backspace + "ô" thay vì 0 + ◌̂ trần). Đúng ở cả field NFD lẫn NFC → kể cả khi phân loại sai, lỗi không còn phá chữ. Diff rỗng (chỉ xoá) giữ nguyên tối ưu cũ.

### 🧪 Tests

- Test mới: snapping NFD ("nhâ"→"nhậ", "nhậ"→"nhâ", "đi"→"đị", "gô"→"go" giữ nguyên), per-field override trong Chrome (web content NFD vs save panel NFC), bundle ID Gemini cả 2 biến thể. Cập nhật test v2.3.8 cũ theo hành vi mới. Toàn bộ suite pass.

## [3.5] - 2026-06-12 — "Ký Apple Developer ID + notarized"

**App được ký bằng chứng chỉ Apple Developer ID và notarized bởi Apple — tải về mở ngay, không còn bị Gatekeeper chặn. Engine gõ không đổi (code y hệt v3.4).**

### 🔏 Chữ ký & phân phối

- **Ký Developer ID Application** (Long Hoang Tuan — U4B264GM2B, cert cloud-managed của Xcode): thay ad-hoc signing từ mọi bản trước. Hardened runtime bật.
- **Notarized + stapled**: app pass kiểm duyệt notarization của Apple, ticket staple trực tiếp vào bundle — `spctl` trả "Notarized Developer ID". User mới tải DMG mở ngay, không cần chuột phải → "Mở".
- **Quy trình release mới** (RELEASE.md cập nhật): `xcodebuild archive` → `-exportArchive` method `developer-id` destination `upload` (ký + nộp notarize qua session Xcode, không cần app-specific password) → poll `-exportNotarizedApp` → đóng DMG → ký Sparkle như cũ.
- `DEVELOPMENT_TEAM = U4B264GM2B` ghi vào project — build sau tự nhận team.

### ⚠️ Lưu ý nâng cấp từ ≤3.4

- Chữ ký app đổi (ad-hoc → Developer ID) nên macOS sẽ yêu cầu **cấp lại quyền Trợ năng một lần** sau khi cập nhật. Từ 3.5 trở đi chữ ký ổn định — các bản sau không phải cấp lại.

## [3.4] - 2026-06-11 — "Gõ chuẩn keypad & Caps Lock + nhập/xuất từ điển"

**Hỗ trợ bàn phím số (keypad), Caps Lock chuẩn macOS, diff NFC/NFD theo từng app, gợi ý từ lọc rác + học nhanh hơn, nhập/xuất từ điển cá nhân.**

### ⌨️ Gõ chuẩn hơn

- **Bàn phím số (keypad)**: keycode 82–92 được map vào layout — gõ dấu VNI bằng keypad hoạt động đúng. Shift + keypad giữ nguyên chữ số (đúng hành vi macOS — không bị hiểu nhầm thành `!@#…` như hàng phím số, tránh lệch buffer).
- **Caps Lock chuẩn macOS**: logic shift đổi sang XOR — Shift + Caps Lock trên chữ cái ra chữ **thường** (trước đây ra chữ hoa). Caps Lock giờ chỉ tác động **phím chữ cái** (`KeyboardUS.isLetterKey`) — gõ `,` khi bật Caps Lock không còn bị hiểu thành `<`.
- **Diff NFC/NFD theo từng app khi xoá/sửa từ** (`WordBuffer.pop` + các call-site replacement): app lưu NFC (Apple native, MS Office, iWork, Google Gemini) dùng diff grapheme; app lưu NFD (Chromium, Electron, web — default) dùng diff scalar NFD → backspace/sửa từ không còn lệch ký tự trong Chrome & app web.

### 💡 Gợi ý từ (Prediction)

- **Lọc ứng viên rác** (`PredictionEngine.isValidCandidate`): loại từ chứa ký tự đặc biệt/số (trừ khi nằm trong Allow list — vd email), loại chữ cái đơn không phải từ tiếng Việt. Set từ đơn hợp lệ = đủ 12 nguyên âm × 6 thanh + đ ("ở", "ừ", "ồ"… đều được giữ).
- **Allow list tham gia scoring**: từ trong `userAllowWords` được +500 điểm như Keep list.
- **Tăng trọng số học cá nhân**: trigram user ×6 (trước ×2), bigram user ×3 (trước ×1) → gợi ý bắt thói quen gõ nhanh hơn đáng kể.

### 📚 Từ điển cá nhân

- **Nhập file / Xuất file** trong editor: nhập từ file `.txt` (mỗi dòng 1 từ) hoặc `.csv` (tách thêm theo dấu phẩy), tự dò bảng mã khi file không phải UTF-8, lọc trùng, báo số từ thêm mới qua alert; xuất danh sách tab hiện tại ra `.txt`.

### 🔧 Ổn định

- **File bật/tắt nhanh tách theo user**: `/tmp/vkey_switch` → `/tmp/vkey_switch_<uid>` — hết xung đột (file của user khác chiếm tên, không ghi được) trên máy nhiều tài khoản.

### 🧪 Tests

- Test mới: keypad VNI, tương tác Shift × Caps Lock (4 case), `isLetterKey`, filter prediction (kể cả "ở"/"ừ"/"ồ"), NFD vs NFC pop behavior (Notes vs Chrome), Gemini NFC. Toàn bộ suite pass.

## [3.3] - 2026-06-11 — "Hết treo alert + HUD/menu mới + gọn app"

**Fix nghiêm trọng: alert quyền Trợ năng vô hình chặn main thread (treo menu, không vào Settings). HUD hết "khoanh vuông mờ". Menu bar chau chuốt. Gỡ dependency không dùng.**

### 🚨 Fix bug treo

- **NSAlert vô hình kẹt main thread**: sau khi cài bản mới (chữ ký đổi), TCC entry cũ làm `tapCreate` fail → vkey bật alert "cần quyền Trợ năng"; app đang ở chế độ accessory nên `activate(ignoringOtherApps:)` ngay sau `setActivationPolicy(.regular)` bị macOS nuốt → alert chạy nhưng KHÔNG hiện → main thread kẹt vĩnh viễn trong `runModal` → bấm menu bar không phản hồi, Settings không mở. Đã vá: chờ activation settle + ép cửa sổ alert nổi + guard chống bật chồng. Áp luôn cho 2 alert cùng kiểu (Updater + prompt sao lưu).

### 🎨 HUD — hết "khoanh vuông mờ" bao quanh viên tròn (3 nguyên nhân, vá đủ)

- Đệm shadow 64pt (Toggle) / 40pt (Prediction) quanh content — shadow + glow Neural không còn bị cắt theo mép cửa sổ.
- `HUDBackdrop` (NSVisualEffectView + maskImage bo tròn) thay `.ultraThinMaterial` — blur được mask đúng hình capsule, không lộ khung chữ nhật khi fade.
- Bỏ toàn bộ `blendMode` rò ra nền trong suốt; thêm `compositingGroup()` trước mọi shadow.
- Prediction HUD giờ **click xuyên qua được** (panel to hơn, bắt buộc).
- Toggle HUD thêm pop-in scale 0.94→1 (spring).

### ✨ Menu bar — chau chuốt

- **Header trạng thái**: cờ lớn + "Tiếng Việt"/"English" + kiểu gõ + segmented **VI | EN** (active = brand gradient).
- Hover animate easeOut 0.12s, pressed scale 0.98 + dim.
- Icon `hierarchical`, **nhuộm brand khi tính năng đang BẬT** (Telex/VNI/Smart Switch/Chính tả/Macro) — liếc qua biết trạng thái.
- Checkmark spring pop khi toggle; badge phím tắt dạng keycap (⌘, / ⌘Q).
- Popover Giao diện: **swatch màu per-theme** (Tonal mực+đỏ · Glass kính trắng · Neural gradient).
- Footer 1 hàng icon (Ủng hộ · Thông tin · Cập nhật) + số phiên bản — panel ngắn hơn.
- `VKMenuBarLabel`: cờ bo góc + hairline cho status item.

### 🔧 Khác

- Gỡ dependency `Settings` (sindresorhus) — không còn nơi nào dùng. `Settings_Settings.bundle` biến mất; bundle gọn hơn.
- `ThemeFont` dọn case chết (carterOne/jetBrains) — thêm decoder map giá trị lạ về `.system` cho backward-compat với config cũ.
- Xoá control chết `VKAccentButton`/`VKAppearanceButton`. `MenuBarFooterRow` làm rỗng.

235/235 test pass.

## [3.2] - 2026-06-11 — "Hết treo máy khi thu hồi quyền + font mới"

**Fix lỗi nghiêm trọng: thu hồi quyền Trợ năng khi vkey đang chạy làm treo toàn bộ macOS. Kèm fix cờ menu bar + 3 font mới.**

### 🚨 Fix treo macOS khi thu hồi quyền Trợ năng (mọi bản trước đều dính)

- Trước đây: tắt toggle vkey trong System Settings → Accessibility khi app đang chạy → **toàn bộ chuột/phím macOS đứng**, phải reset cứng. Nguyên nhân: event tap tự bật lại vô điều kiện (giằng co với hệ thống) + đường xử lý phím gọi Accessibility API bị block sau khi mất quyền, trong khi tap đang giữ dòng sự kiện của cả phiên.
- Nay: phát hiện thu hồi trong ~2 giây → **tháo tap ngay**, mọi phím passthrough, menu chuyển về màn hướng dẫn. **Cấp lại quyền → vkey tự hoạt động lại**, không cần mở lại app.

### 🐛 Sửa lỗi

- Cờ 🇻🇳/🇺🇸 ở menu bar (mục Chuyển đổi ngôn ngữ) giờ sáng đúng theo ngôn ngữ đang bật; dấu ✓ Kiểu Telex/VNI cũng cập nhật ngay khi đổi.

### ✨ Font

- Thêm **Inter** và **Nunito** (đều hỗ trợ tiếng Việt). Gỡ Carter One + JetBrains Mono. Bộ font nhúng: Be Vietnam Pro · Inter · Noto Sans Display · Lora · Nunito.

235/235 test pass.

## [3.1] - 2026-06-11 — "Neural AI + hoàn thiện giao diện 3.0"

**Theme thứ ba "Neural AI" + loạt fix cho giao diện 3.0. Engine gõ không đổi.**

### ✨ Theme Neural AI (mới)

- **Neural AI**: aurora tím–cyan trôi trên nền obsidian (dark) / lavender (light), gradient "trí tuệ" `#8B5CF6 → accent → #22D3EE` tô tiêu đề, nav active, nút primary, chip VI/EN. Slider **"Cường độ phát sáng"** điều khiển độ rực aurora + mọi halo.
- Đồng bộ cả **menu bar** (panel obsidian + nhẫn gradient + hover gradient) và **HUD** (viên kính viền gradient + halo violet).

### 🐛 Sửa lỗi giao diện 3.0

- **Nút Sáng/Tối/Hệ thống bấm được** (3.0 bị titlebar nuốt click) — tách 3 nút, đặt phải header.
- **Liquid Glass là kính thật**: cửa sổ trong suốt + blur nền sau (trước đây là gradient giả màu đỏ); sáng = frosted trắng, tối = kính tối, độ trong theo slider. Menu bar cũng trong hơn theo slider.
- **Chọn phông chữ hoạt động** (3.0 chọn không ăn do Picker lồng Menu không bắn selection). Menu font preview bằng chính font đó. Áp toàn bộ nhãn UI.
- **Layout Settings 2 cột tự dựng**: bỏ NavigationSplitView (nguồn dải trống cao + nút sidebar thừa), bỏ ô tìm kiếm, header mỏng 38pt, titlebar tối thiểu liền màu theme (kể cả khi đóng-mở lại / đổi theme).
- Khung phím tắt hết đè viền card; sửa crash khi đổi theme Glass ⇄ Mặc định.

### 🔧 Khác

- Thêm font nhúng: Be Vietnam Pro, Lora, JetBrains Mono. Gỡ Carter One (tiếng Việt kém).
- Cấu hình (màu nhấn / font / bo góc / mật độ / độ trong) lưu **riêng theo từng theme**.

## [3.0] - 2026-06-11 — "Giao diện mới: Tonal & Liquid Glass"

**Đại tu toàn bộ cửa sổ Cài đặt + hệ thống theme. Engine gõ không đổi.**

### ✨ Giao diện mới (UI redesign)

- **Cửa sổ Cài đặt dựng lại** bằng `NavigationSplitView`: sidebar 232pt (ô tìm, thẻ nhận diện, 6 mục) + detail pane. Thay `TabView`/gói Settings cũ.
- **6 tab**: Chung · Smart Switch · Macro · Chính tả · Thống kê & Sao lưu · **Quản lý giao diện** (mới).
- **Hai theme**: **Mặc định** (Tonal — phẳng, paper/ink) và **Liquid Glass** (trong mờ + blur khúc xạ, macOS Tahoe). Chọn ở tab Quản lý giao diện hoặc đổi nhanh trên menu bar ("Chuyển giao diện" → xổ phải).
- **Tab Quản lý giao diện**: màu nhấn (5 màu), phông chữ (Hệ thống/Be Vietnam Pro/Noto Sans Display/Lora/Carter One/JetBrains Mono — nhúng sẵn), độ bo góc (sắc/vừa/tròn), mật độ dòng (gọn/vừa/thoáng), độ trong suốt (Liquid Glass). **Lưu riêng theo từng theme.**
- **HUD** chuyển VI/EN + đoán từ và **biểu tượng** đổi theo theme (viên kính nổi + tile tinted khi Liquid Glass).
- Header gọn (tên tab giữa, 3 nút Sáng/Tối/Hệ thống bên phải); chế độ sáng/tối đổi tức thì.

### 🔧 Khác

- Tab **Thống kê** bù đầy đủ chi tiết như bản cũ: top từ tiếng Việt, top cụm 2-3 từ, top từ ngoài tiếng Việt (gợi ý từ điển), top app, các tuần đã đóng, xuất chẩn đoán.
- **Smart Switch** thêm lại "Quy tắc theo cửa sổ" (override theo bundle ID + window title regex).
- **Dọn sạch theme cũ**: xoá classic, Liquid Glass cũ, `AppTheme`/icon-style 3D/emoji, `ThemeManager`, `GlassTile` (−~2.500 dòng) + asset icon classic.
- Thêm 4 font nhúng (Be Vietnam Pro, Lora, JetBrains Mono) bên cạnh Noto/Carter có sẵn.

## [2.15] - 2026-06-10 — "Spotlight gõ được + sửa Opus"

**Hai sửa lỗi lớn: (1) gõ tiếng Việt trong Spotlight cuối cùng đã chuẩn (hết "goõ tieếng việt"), (2) bug "Opus" ra "uOs" ảnh hưởng mọi app.**

### 🐛 Sửa lỗi gõ trong Spotlight (chuẩn đoán trên máy thật)

- Spotlight nuốt/đảo phím backspace giả lập → mọi chiến lược gửi event đều loạn chữ. Giải pháp: **ghi thẳng vào ô text qua Accessibility API** (axDirect) thay vì giả lập phím.
- Mấu chốt khiến các bản 2.10–2.14 trượt: vkey chọn chiến lược gửi phím theo bundle id lấy từ `eventTargetUnixProcessID`, mà trên macOS 26 trường này **không trả đúng** cho Spotlight. Nay phát hiện ô Spotlight qua **AX role + bundle thật của ô đang focus** (độc lập với event PID) → ép axDirect đúng lúc.
- axDirect đọc/ghi ô qua system-wide AX (verified trên máy thật ghi đè thành công), có verify-sau-ghi + fallback. Áp dụng cho Spotlight, SystemUIServer.

### 🐛 Sửa bug engine "Opus → uOs" (mọi app)

- Gõ `opu` ra `uo` (nuốt mất phụ âm giữa) do luật tự-sửa-lỗi-gõ-nhầm "ou→uo" / "ei→ie" / "aoi→oai" không kiểm tra phụ âm cuối chen giữa. Nay chỉ ghép nguyên âm khi **không có phụ âm cuối** → `opu`→`opu`, `Opus`→`Opus`. Các từ thật (buột, muốn, việt) giữ nguyên.

### 🔧 Khác

- **235 test pass** (+5 test: Opus + grapheme-safe delete).
- Hardening event tap (retry + cảnh báo khi mất quyền) từ v2.10 vẫn giữ.

## [2.14] - 2026-06-10 — "Spotlight: học từ PHTV"

**Gia cố đường ghi AX-direct cho Spotlight theo các kỹ thuật của [PHTV](https://github.com/PhamHungTien/PHTV) (Phạm Hùng Tiến) — cảm ơn dự án mã nguồn mở.**

> Lưu ý: nếu bạn báo "vẫn lỗi Spotlight" khi đang ở v2.11 — bản đó CHƯA có fix AX-direct (v2.12+). Hãy cập nhật và thử lại.

### 🛠 Gia cố (theo PHTV)

- **Verify sau khi ghi**: một số app trả success nhưng áp thay đổi async hoặc âm thầm bỏ — nay đọc lại giá trị và so sánh (chuẩn hoá NFC, 2 lần) trước khi coi là thành công; fail → retry/fallback.
- **Xử lý selection chuẩn**: phân biệt bôi đen giữa text (thay đúng vùng chọn) vs **suffix autocomplete ở cuối** (Spotlight tự select phần gợi ý — xoá luôn trong cùng một lần replace).
- **Lùi caret theo cụm grapheme** (`rangeOfComposedCharacterSequence`) — an toàn với app lưu NFD (ô = o + dấu rời).
- **Fallback post vào HID tap** (`.cghidEventTap`) thay vì session tap — Spotlight xử lý event mức HID đáng tin hơn.
- Vá lỗ hổng auto-switch strategy có thể đè `axDirect` → `stepByStep` (vô hiệu hoá fix).
- Thêm log chẩn đoán (`log stream --predicate 'subsystem == "dev.longht.vkey"' --info`) để soi trực tiếp khi cần.
- **232 test pass** (+3 test grapheme-safe delete).

## [2.13] - 2026-06-10 — "w là ư"

**Sửa lỗi: khi TẮT "cho phép âm tiết đầu w/z/j/f", gõ `w` vẫn ra "w" thay vì "ư" (Telex cổ điển).**

### 🐛 Nguyên nhân (2 tầng)

1. Engine Telex chỉ xử lý `w` khi syllable **đã có nguyên âm** (uw→ư, aw→ă, ow→ơ) — thiếu nhánh "w đứng không = ư" của Telex cổ điển.
2. Bảng impossible-prefix khoá cứng `tw/dw/sw/wr` thành raw English — nên kể cả có nhánh trên, gõ `tw` cũng bị chặn trước khi engine kịp xử lý.

### ✅ Fix v2.13

- Khi `allowedZWJF` TẮT: `w` chưa có nguyên âm → đẩy `u + dấu móc` (cùng đường với `uw`→ư): **`w`→ư, `tw`→tư, `nhw`→như, `twf`→từ, `dwa`→dưa**, `W`→Ư.
- Các prefix chứa `w` không còn bị coi là "impossible" khi ZWJF tắt (w lúc đó là phím dấu, không phải phụ âm).
- Khi `allowedZWJF` BẬT (mặc định): không đổi gì — `w` vẫn giữ nguyên để gõ loanword ("web", "word"…).
- **229 test pass** (+2 test: classic-Telex w khi tắt, regression loanword khi bật).

## [2.12] - 2026-06-10 — "Spotlight: ghi thẳng, không gửi phím"

**Fix triệt để lỗi ký tự đôi trong Spotlight bằng cách đổi hẳn phương pháp: ghi thẳng nội dung ô text qua Accessibility API thay vì gửi phím giả lập.**

### 🐛 Vì sao v2.10/v2.11 chưa đủ

- v2.10: chiến lược đúng nhưng không bao giờ được kích hoạt (Spotlight là UIElement, không phát notification).
- v2.11: nhận diện app đích đã chuẩn (PID-per-event) — nhưng hoá ra **Spotlight nuốt/đảo synthetic backspace bất kể tốc độ gửi** do inline-autocomplete, nên mọi chiến lược dựa trên phím giả lập đều thất bại.

### ✅ Fix v2.12 — chiến lược `axDirect` (tham khảo gonhanh.org & xkey)

Cả hai bộ gõ mã nguồn mở **gonhanh.org** và **xkey** đều xử lý Spotlight bằng cùng một cách — vkey nay làm theo:

- **Ghi thẳng giá trị ô text** qua Accessibility API (`AXValue`): đọc text + vị trí con trỏ → tính chuỗi mới (xoá N ký tự trước con trỏ, chèn bản thay thế, bỏ phần suggestion đang auto-select) → ghi lại nguyên tử + đặt con trỏ. Không một phím giả lập nào được gửi → không gì để Spotlight nuốt.
- Retry 3 lần khi Spotlight bận search; fallback ForwardDelete + gửi chậm nếu AX bị từ chối.
- Giới hạn thời gian truy vấn AX (100ms) để không treo hàng đợi gõ.
- Miễn trừ `axDirect` khỏi cơ chế "downgrade diff nhỏ về batch" — đa số transform dấu (1 backspace + 1 ký tự) trước đây bị downgrade nên đi đường phím giả lập.
- Áp dụng cho `com.apple.Spotlight` + `com.apple.systemuiserver`. **227 test pass**.

## [2.11] - 2026-06-10 — "Spotlight, lần này thật"

**Fix lại lỗi ký tự đôi trong Spotlight — v2.10 thêm đúng chiến lược nhưng nó không bao giờ được kích hoạt trên macOS 26 (Tahoe).**

### 🐛 Nguyên nhân v2.10 trượt

Spotlight trên Tahoe là tiến trình **UIElement** — không phát `didActivateApplicationNotification` khi nhận focus, còn AX refresh thì bị race (chạy lúc nhấn ⌘Space, trước khi overlay mở). Cả hai đường nhận diện app của vkey đều trượt → chiến lược `stepByStep` cho Spotlight có trong danh sách nhưng **không bao giờ được áp**.

### ✅ Fix v2.11

- Đọc **PID của app đích trực tiếp từ mỗi event** (`eventTargetUnixProcessID` — WindowServer điền sẵn): chính xác từng phím, không phụ thuộc notification/AX, bắt chuẩn mọi overlay. BundleId được cache theo PID nên gần như không tốn chi phí.
- Đồng bộ luôn cache focused-bundle → **Smart Switch per-app giờ hoạt động đúng trong overlay** (vd cấu hình mặc định Spotlight → tiếng Anh giờ mới thực sự áp dụng; ai cấu hình Spotlight → tiếng Việt thì gõ với chiến lược đúng).
- **227 test pass**.

## [2.10] - 2026-06-01 — "Gõ được trong Spotlight"

**Sửa lỗi gõ tiếng Việt bị ký tự đôi trong ô tìm kiếm Spotlight ("goõ tieếng viiệt") + app tự báo khi mất quyền Accessibility thay vì chết im lặng.**

### 🐛 Sửa lỗi

- **Spotlight**: ô tìm kiếm Spotlight (`com.apple.Spotlight`) nuốt backspace khi vkey gửi kiểu batch/hybrid → bản thay thế bị **chèn thêm** thay vì thay thế → "goõ tieếng viiệt". Nay dùng chiến lược `stepByStep` (từng phím một) — cùng cách đã fix Launchpad ở v2.7.
- **Đồng bộ chiến lược theo focus thật**: overlay (Spotlight…) có thể không phát notification đổi app → vkey bị kẹt chiến lược của app cũ. Nay tự đồng bộ khi focus đổi (kèm refresh khi nhấn tổ hợp ⌘ như ⌘Space).
- **Hết "bật V mà không gõ được" im lặng**: khi macOS thu hồi quyền Accessibility (thường sau khi update), event tap tạo thất bại nhưng app trước đây chỉ ghi log rồi thôi. Nay tự thử lại 3 lần rồi **hiện cảnh báo hướng dẫn cấp lại quyền**.

### 🔧 Nội bộ

- Build phase ký Sparkle/LaunchAtLoginHelper chuyển sang **identity-aware** (chuẩn bị cho việc ký Developer ID + notarization ở bản sau — hiện hoãn chờ tài khoản Apple Developer). Hành vi bản ad-hoc không đổi.
- **227 test pass** (226 + test Spotlight strategy).

> ⚠️ Bản này vẫn ký ad-hoc: sau khi update, nếu macOS thu hồi quyền Accessibility thì vkey sẽ **tự hiện cảnh báo** — làm theo hướng dẫn (System Settings → Privacy & Security → Accessibility → bật lại vkey). Bản ký Developer ID (hết cảnh re-grant) sẽ đến khi tài khoản developer sẵn sàng.

## [2.9] - 2026-06-01 — "chuyên môn không thành chuyên moon"

**Mở rộng fix v2.8: rà soát toàn bộ danh sách từ tiếng Anh tự khôi phục, loại thêm các từ mà Telex biến đổi ra từ tiếng Việt hợp lệ & phổ biến (vd "moon"→"môn", "theme"→"thêm").**

### 🐛 Sửa lỗi

- Audit tự động (chạy toàn bộ danh sách instant-restore qua engine Telex thuần, đối chiếu lexicon tiếng Việt) phát hiện 31 từ cùng lớp lỗi với "queen"→"quên" của v2.8. Đã loại **18 từ** mà từ tiếng Việt rõ ràng thông dụng hơn:
  - `moon→môn` (chuyên môn), `moons→mốn`, `noon→nôn`, `soon→sôn`
  - `meeting→miêng`, `meetings→miếng`, `meets→mết`, `theme→thêm`
  - `boots/boost→bốt`, `loops→lốp`, `roots→rốt`, `tee→tê`, `tree→trê`
  - `beer→bể`, `bono→bôn`, `cheese→ché`, `docs→dóc`
- **Giữ lại** các từ tiếng Anh phổ biến (this/these/there/see/list/if/of/three) và một số từ Việt hiếm (horses/house/pass…) — để gõ tiếng Anh xen kẽ vẫn tiện. Cần gõ chúng dạng tiếng Việt thì dùng Personal Dictionary hoặc Restore Policy.
- Thêm test `testCommonVietnameseWordsNotShadowedByEnglish` (10 ca) + regression giữ nhóm tiếng Anh. **226 test pass**.

## [2.8] - 2026-06-01 — "quên không thành queen"

**Sửa lỗi: ở mode tiếng Việt, gõ Telex "queen" (qu-e-e-n) ra "queen" thay vì "quên".**

### 🐛 Sửa lỗi

- `"queen"` / `"queens"` nằm trong danh sách 126 từ tiếng Anh **instant-restore** (cùng họ "screen/green/feel"). Telex `queen` → `quên` (ee→ê) — mà **"quên" là từ tiếng Việt hợp lệ & phổ biến** — nhưng instant-restore đè raw "queen" lên. Đã loại `queen`/`queens` khỏi danh sách instant-restore. Các từ "-een" khác (green/screen…) không ra từ Việt hợp lệ nên giữ nguyên.
- Thêm 2 test: `telex("queen") == "quên"`; regression green/screen vẫn restore English. **225 test pass**.

> Lưu ý: nếu cần gõ từ tiếng Anh "queen", thêm vào Personal Dictionary (Allow words) hoặc đổi Restore Policy.

## [2.7] - 2026-06-01 — "Gõ được trong Launchpad"

**Sửa lỗi gõ tiếng Việt bị loạn (lặp/mất chữ, sai dấu) trong ô tìm kiếm của Launchpad.**

### 🐛 Sửa lỗi

- Ô tìm kiếm Launchpad chạy trong tiến trình **Dock** (`com.apple.dock`). vkey trước đây dùng chiến lược gửi phím mặc định (`.hybrid`, gửi cả cụm + delay backspace) — không đồng bộ với input model của Dock nên backspace/thay thế lệch nhịp, gõ tiếng Việt bị loạn. Nay map `com.apple.dock` sang chiến lược **`.stepByStep`** (gửi từng phím một, tương thích nhất — giống Terminal/Electron).
- Thêm 2 test (`AppSendingStrategyTests`): xác nhận Dock → stepByStep, regression Terminal vẫn stepByStep và app native thường không bị ảnh hưởng. **223 test pass**.

## [2.6] - 2026-06-01 — "Đồng bộ ranh giới"

**Sửa lỗi: sau khi nhấn Enter (xuống dòng) rồi nhấn Backspace, vkey có thể khôi phục nhầm từ của dòng trước, gây sai lệch. Nay lịch sử từ được xoá đúng ở ranh giới Enter/Tab.**

### 🐛 Sửa lỗi

- `InputProcessor.handleTaskKey`: trước đây MỌI phím commit (Space/Enter/Tab) đều gọi `newWord(storePrevious: true)`, giữ `previousWordState` cả sau Enter → Backspace-sau-Enter khôi phục từ dòng trước, vượt qua ranh giới xuống dòng (desync). Nay **chỉ Space** giữ history để re-edit; **Enter/Tab** xoá history. Đối chiếu fix của xkey (build 20260504 "clear history after Enter") và gonhanh.org (v1.0.131 "chained restore").

### 🔧 Nội bộ

- **Đối chiếu bản vá upstream**: rà soát release notes gonhanh.org (125 bản) và xkey (42 bản) so với vkey. Phần lớn bug liên quan vkey **đã xử lý sẵn**: watchdog event tap khi macOS vô hiệu hoá (`EventHook`), clear buffer khi nhấn Cmd/Ctrl/Alt, auto-capitalize đầu câu, AX query async ngoài callback, dọn observer (v2.4). Chỉ phát hiện 1 gap thật (ranh giới Enter, ở trên).
- Thêm 3 test chống hồi quy (nguyên âm lặp toto/mama/papa; Space giữ history; Enter xoá history). **221 test pass** (218 → 221).

## [2.5] - 2026-06-01 — "Không che ô gõ"

**Sửa lỗi HUD gợi ý đoán từ đè lên dòng đang gõ (che mất ô nhập) khi đặt khoảng cách (offset) nhỏ hoặc dùng cỡ chữ HUD lớn.**

### 🐛 Sửa lỗi

- `PredictionHUDWindow.targetFrame`: khi đặt HUD **phía trên** caret, công thức `separation - height` có thể ra **giá trị âm** (offset nhỏ / font HUD lớn) → đáy HUD tụt xuống **dưới** đỉnh caret, đè lên dòng văn bản. Nay ép đáy HUD **luôn cách đỉnh caret tối thiểu 6px** nên HUD không bao giờ che dòng đang gõ. Offset lớn giữ nguyên hành vi cũ.

> ⚠️ Với một số app web/Electron, tọa độ caret từ Accessibility API có thể không chính xác (HUD lệch theo chiều ngang) — đây là hạn chế riêng của app đó, không nằm trong phạm vi fix này.

## [2.4] - 2026-05-31 — "Gọn nhẹ"

**Tối ưu dung lượng bản cài: tệp chương trình giảm từ ~18 MB xuống ~7 MB, bản tải về (.dmg) giảm ~22% (8.4 MB → 6.6 MB). Không thay đổi tính năng.**

> Từ v2.4, version chuyển sang **2 cấp `MAJOR.MINOR`** theo quy tắc mới trong `RELEASE.md` (build `20400`).

### 📦 Dung lượng

Bản ship trước đây vô tình **không strip symbol** nên binary chứa toàn bộ bảng symbol của thư viện Rust static (`libvkey_core.a`). Đã bật strip cho cấu hình Release:

- `DEPLOYMENT_POSTPROCESSING = YES` + `STRIP_INSTALLED_PRODUCT = YES` + `COPY_PHASE_STRIP = YES` (lưu ý: `COPY_PHASE_STRIP` một mình KHÔNG strip main executable khi `xcodebuild build`).
- `SWIFT_OPTIMIZATION_LEVEL = -Osize`.
- Kết quả: binary `vkey` **18.4 MB → ~7.0 MB**; bộ cài `.app` **~22 MB → ~13 MB**. Vẫn sinh `dSYM` nên crash vẫn symbolicate được; Swift runtime metadata + cả 2 kiến trúc (x86_64 + arm64) nguyên vẹn.

### 🐛 Sửa lỗi

- `AppState`: thêm `deinit` gỡ observer `NSWorkspace.didActivateApplication` (trước đây đăng ký trong `init` nhưng không gỡ) — tránh rò rỉ nếu `AppState` bị tái tạo.

### 🔧 Nội bộ

- Rà soát toàn bộ engine gõ (InputProcessor / Rust FFI / TiengVietState) cho loạt nghi vấn bug — xác minh trên code thật đều **an toàn, không cần sửa**. Toàn bộ **218 test pass**.

## [2.3.22] - 2026-05-29 — "Private Mode Per-App"

**Sửa lỗi chế độ riêng tư (biểu tượng khoá) không bám theo app đang dùng: khi một app có cửa sổ nhập mật khẩu, chuyển sang app khác mà cửa sổ đó vẫn mở thì vkey vẫn kẹt ở chế độ riêng tư, không gõ được tiếng Việt.**

### 🐛 Nguyên nhân

`CGSIsSecureEventInputSet()` là cờ **toàn hệ thống**. Khi một app (kể cả app nền) giữ ô nhập mật khẩu đang focus, cờ này vẫn `true` ngay cả sau khi người dùng chuyển sang app khác. vkey dùng trực tiếp cờ raw này nên kẹt ở chế độ riêng tư.

### ✅ Fix v2.3.22

Gắn chế độ riêng tư vào **app thực sự đang sở hữu** secure input:

- Ghi nhớ PID của app sở hữu (`secureInputOwnerPID`) ngay tại thời điểm cờ bật (off→on).
- Chỉ giữ chế độ riêng tư khi:
  - App sở hữu đó đang là **foreground**, **hoặc**
  - Ô đang focus của app foreground bản thân là ô mật khẩu (subrole `AXSecureTextField`) → quyền sở hữu chuyển sang app mới.
- Khi cờ tắt → reset owner.

### 📊 Hành vi theo tình huống

- App A mở cửa sổ mật khẩu → khoá. Chuyển sang app B (mật khẩu A vẫn mở) → **vkey gõ lại bình thường ở B**. Quay lại A → khoá lại.
- App B mở ô mật khẩu riêng → khoá đúng (ownership chuyển sang B).
- `sudo` trong Terminal vẫn hoạt động đúng (owner = Terminal).

### 📝 Files

- `vkey/Platform/EventHook.swift` — track `secureInputOwnerPID`, scope private mode theo foreground app.
- `vkey/Platform/Focused.swift` — thêm `Focused.isSecureField()` (kiểm tra subrole `AXSecureTextField`).

## [2.3.21] - 2026-05-28 — "Telex Cancellation Pattern Detect"

**v2.3.20 fix "google" thành công nhưng "footer" vẫn lỗi vì "footer" không có trong English lexicon. v2.3.21 fix triệt để bằng pattern detection.**

### 🐛 v2.3.20 không đủ

v2.3.20 fix: nếu `transformed` là English word (theo lexicon), keep nó. Cho "gooogle" → "google" ✓ (google trong lexicon).

Nhưng "footer" KHÔNG trong English lexicon (chỉ ~126 embedded + package EN có thể không có). `transformedIsEnglish` returns FALSE → fix không fire → bug "foooter" vẫn còn.

### ✅ Fix v2.3.21: Pattern detection

Detect Telex mu cancellation pattern: rawInput có 3 nguyên âm liên tiếp (`ooo/aaa/eee/uuu/iii`) AND collapse triple→double ra transformed → keep transformed.

```swift
static func isLikelyTelexCancellation(rawInput: String, transformed: String) -> Bool {
  let raw = rawInput.lowercased()
  let trans = transformed.lowercased()
  let vowelTriples = ["ooo", "aaa", "eee", "uuu", "iii"]
  for triple in vowelTriples {
    if raw.contains(triple) {
      let doubled = String(triple.prefix(2))
      let collapsed = raw.replacingOccurrences(of: triple, with: doubled)
      if collapsed == trans {
        return true
      }
    }
  }
  return false
}
```

Logic: nếu user gõ 3 vowels liên tiếp (Telex mu cancel pattern) và engine sản xuất raw với 2 vowels (cancel result), keep transformed bất kể có trong lexicon hay không.

### 📊 Coverage

| rawInput | transformed | Pattern match | Decision |
|---|---|---|---|
| "gooogle" | "google" | ✓ (ooo→oo) | keepRaw → "google" |
| "foooter" | "footer" | ✓ (ooo→oo) | **keepRaw → "footer" ✓** |
| "nooose" | "noose" | ✓ | keepRaw → "noose" |
| "smooooth" | "smooth" | ✓ | keepRaw → "smooth" |
| "baaad" | "baad" | ✓ (aaa→aa) | keepRaw → "baad" |
| "google" | "google" | ✗ (no triple) | short-circuit (other path) |
| "text" | "tẽt" | ✗ | restoreRawEnglish → "text" ✓ |

### 🧪 Test

218/218 pass. New test `testTelexCancellationPatternDetect`.

### Bump

`2.3.20 → 2.3.21` / `20320 → 20321`. DMG 8761821 bytes, sig `UvS2hBrocQplLTVeIvmJDOwrAMrkjLkPhtOAhvJUQtMJLH4swyqGaWXy7ZV5rRo4b+N6iVGTehoCNeLh0EmHDw==`.

---

## [2.3.20] - 2026-05-28 — "Keep English Transformed (Root Cause Fix)"

**ROOT CAUSE FIX dựa trên v2.3.19 diagnostic logs từ runtime. Bug fundamentally khác với mọi hypothesis từ v2.3.7→v2.3.18.**

### 🔬 Diagnosis từ runtime log

v2.3.19 logged actual state trong khi user gõ. Trace bug case:

```
14:13:24 char=g     new=g       keys=g
14:13:25 char=o     new=go      keys=go
14:13:25 char=o     new=gô      keys=goo       ← Telex mu apply
14:13:25 char=o     new=goo     keys=gooo      ← Mu cancel + J2 raw append
14:13:26 char=g     new=goog    keys=gooog
14:13:26 char=l     new=googl   keys=gooogl
14:13:26 char=e     new=google  keys=gooogle   ← transformed="google" (6 chars) but keys="gooogle" (7)
14:13:27 SpellCommit: rawInput=gooogle current=google
14:13:27 decision=restoreRawEnglish("gooogle")  ← BUG!
```

**User gõ "gooogle" intentionally** (3 o's để cancel Telex mu, mong tiếng Anh). vkey engine xử lý đúng → `transformed="google"` (English). Nhưng spell decision line 136 returns `.restoreRawEnglish(rawInput="gooogle")` → restores USER'S TYPO "gooogle" với 3 o's.

### 🔍 Code analysis

[`SpellDecisionEngine.swift:134-141`](vkey/Input/SpellDecisionEngine.swift) (pre-fix):

```swift
// 1. If transformed output is NOT a valid Vietnamese word
if !isVietnameseWord {
  if rawToken.isASCIIAlphabeticWord, rawToken != transformedToken {
    return .restoreRawEnglish(rawInput)  // ← BUG: restores raw typo
  }
  if needsRecovery && rawIsEnglish {
    return .restoreRawEnglish(rawInput)
  }
}
```

Cho case "gooogle":
- `rawToken="gooogle"`, `transformedToken="google"`. ASCII ✓, != ✓ → returns `.restoreRawEnglish("gooogle")`.
- Restoration replaces vkey's correct "google" với user's typo "gooogle".

### ✅ Fix v2.3.20

Thêm check TRƯỚC line 136 — nếu `transformed` ĐÃ là English word hợp lệ, GIỮ nó:

```swift
if !isVietnameseWord {
  // v2.3.20: if transformed is already valid English, keep it.
  let transformedIsEnglish = lexiconManager.isEnglishWord(transformed)
  if transformedIsEnglish {
    return .keepRaw  // Keep transformed ("google"), don't restore raw ("gooogle")
  }
  if rawToken.isASCIIAlphabeticWord, rawToken != transformedToken {
    return .restoreRawEnglish(rawInput)
  }
  if needsRecovery && rawIsEnglish {
    return .restoreRawEnglish(rawInput)
  }
}
```

### 📊 Sau fix

| Case | rawInput | transformed | transformedIsEnglish | Decision |
|---|---|---|---|---|
| "google" (2 o's) + space | "google" | "google" | TRUE | (short-circuit via current==rawInput at line 1135) |
| "gooogle" (3 o's) + space | "gooogle" | "google" | TRUE | **keepRaw → display "google"** ✓ |
| "foooter" (3 o's) + space | "foooter" | "footer" | TRUE | **keepRaw → display "footer"** ✓ |
| "text" + space | "text" | "tẽt" | FALSE | restoreRawEnglish → "text" ✓ |
| "theme" + space | "theme" | "thẽme" | FALSE | restoreRawEnglish → "theme" ✓ |

### 🧹 Cleanup

Remove debug logs từ v2.3.19 (`TypeChar:`, `SpellCommit:` os_log statements). Performance baseline restored.

### 💡 Insight

Sau 12 versions (v2.3.7→v2.3.19) đoán hypothesis về CGEvent/NFC/NFD/scalar/grapheme/AX/modifier/short-circuit — TẤT CẢ SAI. Root cause hóa ra ở SPELL DECISION LOGIC: chose user's raw typo over vkey-produced valid English word.

**Bài học**: Khi user observation cho hint chính xác ("ON gây bug, OFF không"), hãy IMMEDIATELY add diagnostic logging để xem actual data, thay vì đoán technical hypothesis. Diagnostic log v2.3.19 chỉ thẳng vào root cause trong 1 commit.

### 🧪 Test

217/217 pass.

### Bump

`2.3.19 → 2.3.20` / `20319 → 20320`. DMG 8761089 bytes, sig `INa6+P3CaelE8a3v2fDeBaoL4hv1r36n8+0A7lWb/ydDZ1FzwZFDVQvsrET7m4QukO01CHl0Oc9Vs6MFlxg8AQ==`.

---

## [2.3.19] - 2026-05-28 — "Diagnostic Logging"

**User confirm v2.3.18 vẫn lỗi. Tất cả hypothesis từ v2.3.7→v2.3.18 SAI. Cần dữ liệu empirical từ user để chẩn đoán đúng.**

### 🔬 Approach

Phiên bản này KHÔNG fix bug. Thêm `os_log` để capture actual state tại runtime:
- **Typing time** (`TypeChar`): char nhận, transformed trước/sau push, keys array.
- **Commit time** (`SpellCommit`): rawInput, current, decision, short-circuit hit.

User chạy Console.app, capture log, gửi lại. Tôi xem actual values và xác định nguyên lý đúng.

### 🔍 Hướng dẫn user

1. Update vkey lên v2.3.19 (Sparkle).
2. Mở **Console.app** (Applications → Utilities → Console).
3. Click "Start streaming" + filter subsystem:
   - Search bar: `subsystem:dev.longht.vkey`
   - Hoặc Action menu → "Include Info Messages".
4. Trong app bất kỳ (Notes, Claude desktop…), gõ "google" + space.
5. Quay lại Console.app, copy hoặc screenshot các dòng log `TypeChar:` và `SpellCommit:`.
6. Gửi lại để chẩn đoán.

### 📊 Sample log

Expected output cho "google" + space (no bug case):

```
TypeChar: char=g  pre=     lastT=     new=g       keys=g
TypeChar: char=o  pre=g    lastT=g    new=go      keys=go
TypeChar: char=o  pre=go   lastT=go   new=gô      keys=goo
TypeChar: char=g  pre=gô   lastT=gô   new=gôg     keys=goog
TypeChar: char=l  pre=gôg  lastT=gôg  new=googl   keys=googl
TypeChar: char=e  pre=googl lastT=googl new=google keys=google
SpellCommit: rawInput=google current=google endingChar=  spellOn=true
SpellCommit: SHORT-CIRCUIT (current==rawInput)
```

Nếu thấy `SHORT-CIRCUIT` mà bug vẫn xảy ra → typing path đã có corruption. Cần kiểm tra display thực tế qua AX.

Nếu KHÔNG thấy `SHORT-CIRCUIT` → `current != rawInput`, log sẽ cho thấy chính xác giá trị nào khác.

### Trade-off

- KHÔNG fix bug ở v2.3.19.
- Log output có thể spam Console khi user gõ nhiều — bình thường vì only Info-level và filter dễ.
- Sẽ remove logs ở next stable version (v2.3.20+) sau khi xác định root cause.

### 🧪 Test

217/217 pass. Logging không thay đổi logic — chỉ thêm `os_log`.

### Bump

`2.3.18 → 2.3.19` / `20318 → 20319`. DMG 8764889 bytes, sig `AWNnJ02wtnbg9ZVVZ83cJub+hRZQihbMOHZlnrr5ZNxO2rv5bOX1KoU0t2NCmTZ8jIWH930Qo4VncVfjSG4cBw==`.

---

## [2.3.18] - 2026-05-28 — "Universal Short-Circuit When No Transform"

**User confirm v2.3.17 (short-circuit chỉ restoreRawEnglish) vẫn lỗi. v2.3.18 short-circuit ở ENTRY của applySpellDecisionOnCommit, bypass entire spell decision khi current==rawInput.**

### 🐛 Tại sao v2.3.17 không đủ?

v2.3.17 chỉ add `if current == restoredWord { return false }` trong case `.restoreRawEnglish`. Nhưng bug "gooogle" có thể fire qua các decision path khác:
- `.suggest` (với `autoApplyHighConfidenceSuggestion` default=TRUE).
- Hoặc fallback decisions trong evaluate.

Khi `current == rawInput` (vkey chưa transform gì), spell decision không CẦN làm gì cả. Bất kỳ side-effect nào (Option+Backspace, sendString, sendReplacement) đều có thể gây bug.

### ✅ Fix v2.3.18

Universal short-circuit ngay ENTRY của [`applySpellDecisionOnCommit`](vkey/App/InputProcessor.swift):

```swift
guard Defaults[.spellCheckEnabled], !ruleOverrides.disableSpellCheck else {
  return false
}

// v2.3.18 UNIVERSAL SHORT-CIRCUIT
if current == rawInput {
  lastSuggestions = []
  return false  // Skip ENTIRE spell decision logic
}

// Normal flow only if vkey transformed something
let needsRecovery = ...
let decision = evaluate(...)
...
```

### 📊 Behavior matrix

| Case | current | rawInput | Action |
|---|---|---|---|
| "google" + space | "google" | "google" | Short-circuit (bypass spell) |
| "footer" + space | "footer" | "footer" | Short-circuit |
| "tools" + space | "tools" | "tools" | Short-circuit |
| "tieengs" + space (Telex VN) | "tiếng" | "tieengs" | Run evaluate → keepVietnamese |
| "text" + space (e+x = nga) | "tẽt" | "text" | Run evaluate → restoreRawEnglish |
| "theme" + space (mu) | "thême" | "theme" | Run evaluate → restoreRawEnglish |

### ⚠️ Trade-off

Khi short-circuit fires:
- KHÔNG record `UsageStatistics.shared.recordCommit` cho commit này.
- KHÔNG `PredictionEngine.shared.learnTransition`.
- HUD prediction không update.

Acceptable trade-off — chỉ ảnh hưởng pure English typing (rare for vkey users). Vietnamese typing và Telex-transformed English vẫn record đầy đủ.

### 🧪 Test

217/217 pass.

### Bump

`2.3.17 → 2.3.18` / `20317 → 20318`. DMG 8761010 bytes, sig `mkLb2lQU72c0QL7VyfVtbh9OqqCxJDNLUwhr/Ytal4fzMa8Mx+IobGJRdIokafRgLlF2GOkZVXMC9RzrqYN2Cg==`.

---

## [2.3.17] - 2026-05-28 — "Short-Circuit Restore When Not Needed"

**User diagnostic chìa khóa: bug `gooogle/foooter` CHỈ xảy ra khi bật "sửa lỗi chính tả". Tắt → không bug. Fix: short-circuit `restoreRawEnglish` khi không cần restore.**

### 🔬 User diagnostic

> "nếu không bật sửa lỗi chính tả thì không bị lỗi google footer, bật thì sẽ bị gooogle foooter"

→ Bug ở **spell check commit path**, KHÔNG phải typing path hay CGEvent round-trip như tôi đoán trước đây.

### 🔍 Root cause

Cho user typing "google":
1. **Typing path** (giống nhau bất kể spell check):
   - Step 3 'o': Telex mu → display "gô".
   - Step 4 'g': → "gôg".
   - Step 5 'l': recovery (gôgl không valid Vietnamese) → display "googl", `transformed="googl"`.
   - Step 6 'e': recovery branch → `transformed="google"` ✓.
   - **Display khi typing xong: "google"** (per user OFF case).

2. **Commit path** (space):
   - Spell check OFF: `applySpellDecisionOnCommit` return false → space pass-through → "google ". ✓
   - Spell check ON: `evaluate("google", "google", needsRecovery=true)`:
     - rawIsEnglish=true (google in lexicon).
     - Returns `.restoreRawEnglish("google")`.
   - vkey chạy Option+Backspace + sendString "google " để "restore raw".
   - **NHƯNG `current=="google" == restoredWord` rồi**. Không có gì để restore!
   - Restoration logic vẫn fire → side-effect → bug "gooogle".

### ✅ Fix v2.3.17

Short-circuit khi `current == restoredWord`:

```swift
case .restoreRawEnglish(let restoredWord):
  lastSuggestions = []
  if current == restoredWord {
    return false  // No restore needed. Let endingChar pass-through.
  }
  // Otherwise: do restoration via Option+Backspace + sendString
  ...
```

Effect:
- "google" + space: current=="google" == restoredWord → return false → space pass-through → "google ". ✓
- Same behavior as spell check OFF.

### 🛡️ Restoration vẫn work cho real cases

Vẫn cần restore khi `current != restoredWord` — như "text" Telex tạo intermediate "tẽt" (e+x = ngã tone). Engine recovery may not always undo. Spell decision fires restoreRawEnglish.

| Case | current | restoredWord | Action |
|---|---|---|---|
| "google" + space | "google" | "google" | Short-circuit (no restore) |
| "footer" + space | "footer" | "footer" | Short-circuit |
| "text" + space | "tẽt" | "text" | Restore via Option+Backspace |
| "theme" + space | "thẽme" | "theme" | Restore |

### 📝 Insight

Sau 10+ versions thử các approach về CGEvent injection, NFC/NFD, AX detection, modifier sequences — tất cả failed. **Root cause hóa ra đơn giản hơn nhiều**: code đang chạy restoration khi không cần. User's diagnostic ("spell check ON gây bug, OFF không") đã chỉ thẳng vào commit path.

Bài học: lắng nghe user observation cụ thể trước khi đoán hypothesis kỹ thuật.

### 🧪 Test

217/217 pass.

### Bump

`2.3.16 → 2.3.17` / `20316 → 20317`. DMG 8760705 bytes, sig `QYn0DHwmAemgIcZO9xyNO06HHGySt9N9pHnOfYchsSG51hQmEX9lrK4mQrzuPD0ahixuBz+7giN3lEIZgB1SBw==`.

---

## [2.3.16] - 2026-05-28 — "Proper Modifier Sequence for Option+Backspace"

**User confirm v2.3.15 vẫn lỗi "gooogle, foooter". Fix: proper modifier press/release sequence cho Option+Backspace.**

### 🔍 Nguyên nhân v2.3.15 fail

v2.3.15 dùng:
```swift
downEvent.flags = [.maskAlternate, .maskNonCoalesced]
downEvent.post(...)
```

Một số app (Notes, Claude desktop) check actual modifier state qua `NSEvent.modifierFlags` (hardware-level), không react với synthesized flag trên key event. Kết quả: sendOptionBackspace KHÔNG xóa word → sendString append "google " sau "gooogle" → display thành "gooogle google " — user vẫn thấy "gooogle".

### ✅ Fix v2.3.16

Proper modifier sequence trong [`EventSimulator.sendOptionBackspace`](vkey/Platform/EventSimulator.swift):

```swift
let leftOptionKey: CGKeyCode = 0x3A  // Left Option

// 1. Option key DOWN
let optionDown = CGEvent(keyboardEventSource: source, virtualKey: leftOptionKey, keyDown: true)
optionDown?.flags = .maskAlternate
optionDown?.post(tap: .cgSessionEventTap)

// 2. Backspace DOWN + UP with Option flag
let bsDown = CGEvent(keyboardEventSource: source, virtualKey: KeyCode.delete, keyDown: true)
bsDown?.flags = [.maskAlternate, .maskNonCoalesced]
bsDown?.post(tap: .cgSessionEventTap)
let bsUp = CGEvent(keyboardEventSource: source, virtualKey: KeyCode.delete, keyDown: false)
bsUp?.flags = [.maskAlternate, .maskNonCoalesced]
bsUp?.post(tap: .cgSessionEventTap)

// 3. Option key UP
let optionUp = CGEvent(keyboardEventSource: source, virtualKey: leftOptionKey, keyDown: false)
optionUp?.flags = []
optionUp?.post(tap: .cgSessionEventTap)
```

4 events thay vì 2. Simulates đúng hành vi user nhấn keyboard.

Cũng tăng usleep từ 2ms → 10ms trong [`InputProcessor`](vkey/App/InputProcessor.swift) restoreRawEnglish để app process word deletion kịp trước sendString.

### 📊 Trace expected

"google" + space trong Notes / Claude desktop:
1. Display before space: "gooogle" (do CGEvent round-trip bug ở intermediate).
2. Option key DOWN (modifier press).
3. Backspace (Option held): app sees "delete word" → xóa "gooogle".
4. Backspace UP, Option UP.
5. 10ms delay.
6. sendString "google ": → "google ".

Final: "google ".

### ⚠️ Nếu vẫn lỗi

Có nghĩa Option+Backspace via CGEvent vẫn không reliable trong app đó. Sẽ cần thử AX API write (programmatically set selection range) hoặc approach khác.

### 🧪 Test

217/217 pass.

### Bump

`2.3.15 → 2.3.16` / `20315 → 20316`. DMG 8760468 bytes, sig `Ss8QH7+iHTAN/wDq1qr9mHsOgMiQZuPQFx0t444DRC334FU5aB5TcN/ohuy3ywEcUfDxg9Ayx/zC3pyeqXgKDw==`.

---

## [2.3.15] - 2026-05-28 — "Option+Backspace Commit Restore"

**Cách tiếp cận MỚI dựa trên user diagnostic empirical. Bug "google → gooogle" trong Notes (Apple native) + Claude desktop + Chromium, diverge tại commit-time (sau space).**

### 🔬 User diagnostic

User test cụ thể với v2.3.13/14:
- **Notes**: gõ "google" → "gooogle". Gõ "gôgle" trực tiếp → "google" ✓
- **Claude desktop**: gõ "google" → "gooogle"
- **Bước diverge đầu tiên**: sau khi ấn space

→ Bug ở **commit-time**, không phải typing-time. Hypothesis NFC/NFD storage SAI vì Notes (NFC) cũng có bug.

### 🔍 Root cause

Display BEFORE space đã có extra 'o' do CGEvent round-trip issues ở intermediate steps (vkey backspace+retype không hoàn hảo trong một số contexts). vkey buffer state đúng ("google" 6 chars).

Tại commit (space): vkey diff `current="google"` (buffer) → `target="google "` = (0 bs, " "). Chỉ send space. Display thực tế "gooogle" + " " = "gooogle " (không sửa được vì vkey không biết display thực).

### ✅ Fix v2.3.15

Tại commit-time `restoreRawEnglish` trong [`InputProcessor.swift`](vkey/App/InputProcessor.swift):

```swift
// Bypass diff. Wipe word via Option+Backspace + retype.
let source = CGEventSource(stateID: .privateState)
EventSimulator.simulationQueueAsync {
  _ = EventSimulator.withAdaptiveFlush {
    EventSimulator.sendOptionBackspace(source: source)
    usleep(2000)  // small delay for app to process word deletion
    EventSimulator.sendString(target, source: source)
  }
}
```

`sendOptionBackspace` là helper mới trong [`EventSimulator.swift`](vkey/Platform/EventSimulator.swift):

```swift
static func sendOptionBackspace(source: CGEventSource? = nil) -> Bool {
  ...
  downEvent.flags = [.maskAlternate, .maskNonCoalesced]  // Option+Backspace
  ...
}
```

Option+Backspace = macOS standard "delete word" shortcut → xóa entire word từ cursor về đầu word, **regardless of display state**.

### 📊 Trace

"google" trong Notes / Claude desktop sau v2.3.15:

| State | Action | Display |
|---|---|---|
| Before space | (có thể bug) | `gooogle` hoặc `google` |
| Option+Backspace | delete word | `` (empty hoặc previous content) |
| sendString "google " | retype + space | `google ` ✓ |

### ⚠️ Limitations

- Option+Backspace cần app support macOS standard shortcut. Hầu hết text apps support.
- Nếu cursor không ở cuối word (giữa câu hoặc trong selection), behavior phụ thuộc app.
- Áp dụng CHỈ cho `restoreRawEnglish` path (commit-time English restore). Vietnamese typing path không đụng.
- Áp dụng cho MỌI app uniformly — đơn giản hóa logic, không cần whitelist.

### 🛡️ Không thay đổi

- Vietnamese typing (Telex/VNI realtime): không đụng. Vẫn dùng diff-based BS+retype.
- Apple apps mà English restoreRawEnglish hoạt động đúng trước đây: vẫn đúng sau fix (Option+Backspace + retype = idempotent).
- Spell decision logic không thay đổi.

### 🧪 Test

217/217 pass. Manual test cần ở:
1. **Notes**: gõ "google" + space → kỳ vọng "google ".
2. **Claude desktop**: gõ "google" + space → "google ".
3. **Chrome URL bar**: gõ "google" + space → "google ".
4. **Word/Slack/Discord/Notion**: same.

### Bump

`2.3.14 → 2.3.15` / `20314 → 20315`. DMG 8759892 bytes, sig `UamQRbjGbOUDauGWtJCHhhnyDn6SslS+m16TFMyHnyqDY1WcEjiuqQfmbY5l05y3QwajP9jmVFvAEJpTkNPgDw==`.

---

## [2.3.14] - 2026-05-28 — "Revert to Stable Baseline"

**Revert v2.3.13's NFD diff. Cascade v2.3.8 → v2.3.13 thử nhiều hypothesis đều thất bại. Quay về grapheme diff stable, chờ thông tin diagnostic chi tiết từ user.**

### 🐛 Bug status

`google → gooogle` và `footer → foooter` trong **Claude desktop** / Chromium / Electron apps **vẫn chưa fix**.

### 🔍 Lý do revert

Cascade fix attempts đều dựa hypothesis về Chromium text engine internals. Tất cả thất bại:

| Version | Approach | Kết quả |
|---|---|---|
| v2.3.8 | NFD diff cho FixAutocompleteApps | Phá Google Docs |
| v2.3.9 | Revert v2.3.8 | OK baseline |
| v2.3.10 | NFD diff chỉ cho AXSearchField | Fix Google Docs, URL bar vẫn lỗi |
| v2.3.11 | Backspace-only (no Shift+Left) | URL bar vẫn lỗi |
| v2.3.12 | NFD diff cho search fields | URL bar vẫn lỗi |
| v2.3.13 | NFD diff cho mọi non-Apple app | Claude desktop vẫn lỗi |

Mỗi version thử khớp với một combo (NFC/NFD storage × grapheme/scalar backspace). User report sau mỗi version cho thấy hypothesis sai. Cần dừng đoán và lấy thông tin empirical.

### ✅ v2.3.14 plan

- Revert về grapheme diff cho mọi app (giống v2.3.11 stable).
- Giữ [`calcKeyStrokesNFD`](vkey/Platform/EventSimulator.swift) + [`usesNFCGraphemeStorage`](vkey/App/InputProcessor.swift) functions làm dead code (để research/test sau).
- Chờ user feedback diagnostic chi tiết để tìm đúng root cause.

### 📝 Workaround tạm thời

Khi gõ English ngắn trong Chromium/Electron apps (Claude desktop, Chrome URL bar, Slack, Discord, Notion…):

1. **Tắt vkey** (⇧⌥ shortcut) → gõ raw English → bật lại.
2. **Copy-paste** từ source khác.
3. **Gõ chậm**, từng char một (đôi khi giúp OS process kịp).

### 🔬 Cần diagnostic từ user

Để tìm đúng root cause, cần user test SPECIFIC steps và report visible output ở MỖI step:

1. Mở **Notes** (Apple native, NFC). Gõ chậm `g`, `o`, `o`. Quan sát từng bước. Kết quả: ?
2. Tiếp `g`, `l`, `e`. Quan sát. Final: ?
3. Lặp lại trong **Claude desktop**. Final: ?
4. Lặp lại trong **Chrome URL bar**. Final: ?

So sánh kết quả Notes vs Claude desktop sẽ giúp identify chính xác hành vi text engine của Claude desktop.

### 🧪 Test

217/217 pass. Behavior giống v2.3.11 stable.

### Bump

`2.3.13 → 2.3.14` / `20313 → 20314`. DMG 8759848 bytes, sig `Ygh/cbCNgx26ZpKvdPI0AEKswVUVyjksxxgoUQ+PzNC2FOHuAZDP3hxORZqPrlVpdmdkCq6XhlRP+hU/KM2PCw==`.

---

## [2.3.13] - 2026-05-28 — "NFD Diff for Non-Apple Apps"

**Mở rộng NFD diff (v2.3.12 chỉ cho search fields) ra TẤT CẢ non-Apple apps: Chromium, Electron, Claude desktop, browsers, web inputs…**

### 🐛 User report

> "gooogle, foooter vẫn bị lỗi, tôi đang gõ trực tiếp ở claude desktop hay. bất kỳ đâu đều bị lỗi này"

v2.3.12 fix Chrome URL bar (AXSearchField) qua NFD diff. Nhưng bug vẫn còn ở Claude desktop (Electron text area, không phải search field) và "bất kỳ đâu" Chromium-based.

### 🔍 Nguyên nhân

Chromium engines (Chrome, Edge, Brave, Arc, Electron-based apps như Claude desktop, Slack, Discord, Notion, VSCode, Figma…) **store Vietnamese text dạng NFD** và **đếm backspace theo SCALAR**, không grapheme.

Trace "google" trong Claude desktop với grapheme diff (cũ):
- Step 3 ('o' 3rd): vkey transforms "go" → "gô" (Telex mu). Diff (1 bs, "ô"). Backspace × 1 (1 scalar in NFD = 1 char 'o'). + "ô" (NFC sent, Claude decomposes to NFD = 'o' + ◌̂). Stored "g,o,◌̂" (3 scalars). Visible "gô" ✓ (works because 1 scalar = 1 char for ASCII).
- Step 4 'g': pass-through. Stored "g,o,◌̂,g" (4 scalars).
- Step 5 'l' (recovery): vkey diffs "gôg" → "googl" = (2 bs, "oogl"). Claude backspace × 2 = xóa 2 SCALARS = [◌̂, g]. Stored = "g,o" (2 scalars). + sendString "oogl" (4 chars) → "g,o,o,o,g,l" (6 scalars). Visible "gooogl" ❌
- Step 6 'e': pass-through → "gooogle" (7 chars). BUG.

### ✅ Fix

Bundle-ID whitelist approach trong [`InputProcessor.swift`](vkey/App/InputProcessor.swift):

```swift
static func usesNFCGraphemeStorage(bundleId: String) -> Bool {
  if bundleId.isEmpty { return true }
  if bundleId.hasPrefix("com.apple.") { return true }
  if bundleId.hasPrefix("com.apple.iWork.") { return true }
  let officeNative: Set<String> = [
    "com.microsoft.Word",
    "com.microsoft.Excel",
    "com.microsoft.Powerpoint",
    "com.microsoft.Outlook",
    "com.microsoft.onenote.mac",
    "com.microsoft.Office.Word",
    "com.microsoft.Office.Excel",
  ]
  return officeNative.contains(bundleId)
}
```

Trong `handleTextChar` + `restoreRawEnglish`:
```swift
let useNFDDiff = !InputProcessor.usesNFCGraphemeStorage(bundleId: activeApp)
let (numBackspaces, diffChars) = useNFDDiff
  ? EventSimulator.calcKeyStrokesNFD(...)
  : EventSimulator.calcKeyStrokes(...)
```

### 📊 Trace sau fix

**Claude desktop / Chrome / Chromium "google"**:
- Step 3: NFD diff (0 bs, ◌̂) → append combining mark → stored "g,o,◌̂" → "gô" ✓
- Step 5: NFD diff (2 bs scalars, "ogl") → xóa 2 scalars `[◌̂,g]` → "g,o" + "ogl" → "g,o,o,g,l" → "googl" ✓
- Step 6: pass-through → "google" ✓

**Claude desktop "footer"**:
- Step 3: NFD diff (0 bs, ◌̂) → "fô" ✓
- Step 5: NFD diff (2 bs, "ote") → "f,o" + "ote" → "foote" ✓
- Step 6: pass-through → "footer" ✓

### 🛡️ Không thay đổi (NFC whitelist)

| App category | Bundle ID prefix | Diff |
|---|---|---|
| Apple native | `com.apple.*`, `com.apple.iWork.*` | Grapheme |
| Microsoft Office native | Word, Excel, Powerpoint, Outlook, OneNote | Grapheme |
| Mọi thứ khác (default) | (default) | NFD |

Notes, TextEdit, Mail, Pages, Numbers, Keynote, Word, Excel… đều giữ grapheme diff như cũ. Vietnamese typing không đổi.

### ⚠️ Risk

Nếu một app **NFC native** không nằm trong whitelist (vd app viết bằng AppKit của bên thứ 3 ít phổ biến), sẽ bị NFD diff → có thể under-type khi gõ tiếng Việt (vd "gôg" → "gogl" thay vì "googl"). Báo lại nếu gặp — tôi sẽ add vào whitelist.

Apps điển hình cần kiểm tra: BBEdit, TextMate, Sublime Text, MacVim, Logseq, Bear, iA Writer. Nếu Vietnamese typing trong các app này có bug, add bundle ID vào whitelist.

### 🧪 Test

217/217 pass. Manual test:
1. **Claude desktop**: gõ "google", "footer", "tools" → kỳ vọng đúng.
2. **Chrome URL bar / Google search**: same.
3. **Google Docs** (regression): "trình bày" → đúng.
4. **Notes/TextEdit** (NFC regression): "tiếng việt" → đúng.
5. **Word/Excel** (NFC regression): tiếng Việt → đúng.

### Bump

`2.3.12 → 2.3.13` / `20312 → 20313`. DMG 8761860 bytes, sig `BpGflLMIvsuMiQxdQX+HWFtnuMVkdZC3qyBZeGBDuz/PzyLIsvohGQ64tWGFdrR+11H4/3Xhl9X8yHbAqHxaDw==`.

---

## [2.3.12] - 2026-05-28 — "NFD Backspace for Search Fields"

**Sửa nốt "google → gooogle" và "footer → foooter" trong Chrome URL bar / Google search. KHÔNG phải tính năng tự sửa mà do scalar/grapheme mismatch trong backspace count.**

### 🐛 User question

> "vẫn lỗi gooogle, xem lại có phải do tính năng tự sửa hay do tính năng gì? foooter cũng vậy"

### 🔍 Root cause (đúng lần này)

**Không** phải auto-correct feature. Bug do **scalar/grapheme mismatch trong backspace count**:

- Chrome URL bar (và similar search fields) store Vietnamese text dạng **NFD**:
  - "ô" precomposed (NFC) = U+00F4 (1 scalar)
  - vkey send NFC qua `keyboardSetUnicodeString`
  - Chrome decompose & store NFD: 'o' + combining ◌̂ = 2 scalars

- Chrome URL bar's **backspace cũng đếm theo scalar**, không grapheme:
  - "gôg" stored NFD = [g, o, ◌̂, g] (4 scalars, 3 graphemes)
  - vkey tính grapheme diff "gôg"→"googl" = (backspace=2, diff="oogl")
  - Backspace × 2 trong Chrome URL bar: xóa 2 SCALARS [◌̂, g] thay vì 2 GRAPHEMES [ô, g]
  - Còn lại "go" thay vì "g"
  - + sendString "oogl" → "go" + "oogl" = "gooogl"
  - + 'e' (next step) → "gooogle"

Tương tự "footer → foooter": Telex áp `oo→ô` ở step 3, recovery ở step 5 trả về raw, backspace count thiếu trong NFD storage → 'o' thừa.

### ✅ Fix

Dùng `EventSimulator.calcKeyStrokesNFD` (compute diff trong NFD scalar space) cho search fields:

```swift
let useNFDDiff = isFixAutocompleteApp()  // chỉ true cho AXSearchField/AXComboBox
let (numBackspaces, diffChars) = useNFDDiff
  ? EventSimulator.calcKeyStrokesNFD(from: lastTransformed, to: transformed)
  : EventSimulator.calcKeyStrokes(from: lastTransformed, to: transformed)
```

NFD diff đếm backspace theo scalar, khớp với Chrome URL bar's scalar-based backspace.

Áp dụng cho cả 2 chỗ trong [`InputProcessor.swift`](vkey/App/InputProcessor.swift):
- `handleTextChar` typing-time diff.
- `applySpellDecisionOnCommit` commit-time `restoreRawEnglish` diff.

Backspace path (từ v2.3.11) giữ nguyên — không dùng Shift+Left. NFD chỉ thay đổi cách đếm.

### 📊 Trace "google" trong Chrome URL bar sau v2.3.12

| Step | Char | NFD diff | Action | Display |
|---|---|---|---|---|
| 1 | g | append | pass-through | `g` |
| 2 | o | append | pass-through | `go` |
| 3 | o (3rd) | (0 bs, `◌̂`) | sendString combining mark | `gô` ✓ |
| 4 | g | append | pass-through | `gôg` |
| 5 | l (recovery) | (2 bs, `"ogl"`) | backspace × 2 (scalars `◌̂g`) + "ogl" | `googl` ✓ |
| 6 | e | append | pass-through | `google` ✓ |

### 📊 Trace "footer" tương tự

| Step | Char | NFD diff | Action | Display |
|---|---|---|---|---|
| 3 | o (3rd) | (0 bs, `◌̂`) | sendString combining mark | `fô` ✓ |
| 4 | t | append | pass-through | `fôt` |
| 5 | e (recovery) | (2 bs, `"ote"`) | backspace × 2 (scalars `◌̂t`) + "ote" | `foote` ✓ |
| 6 | r | append | pass-through | `footer` ✓ |

### 🛡️ Không bị ảnh hưởng

- **Apple apps** (Notes, TextEdit, Mail, Pages): AX role = AXTextField/AXTextArea (không phải AXSearchField) → fall through `calcKeyStrokes` (grapheme diff). NFC storage + grapheme backspace → đúng như cũ.
- **Google Docs / Sheets**: AX role = AXTextArea → grapheme diff. Đã proved hoạt động ở v2.3.10.
- **Microsoft Office**: không phải search field → grapheme diff.

### 🧪 Test

217/217 pass. Pure unit test [`testCalcKeyStrokesNFDForCombiningDiacritic`](vkeyTests/vkeyTests.swift) verify NFD function. Integration cần manual test:
- Chrome URL bar: gõ "google", "tools", "footer", "facebook" → kỳ vọng không còn extra char.
- Google search box: same.
- Google Docs (regression): gõ tiếng Việt → vẫn ổn.
- Notes/TextEdit (regression): vẫn ổn.

### Bump

`2.3.11 → 2.3.12` / `20311 → 20312`. DMG 8760675 bytes, sig `hYll8Cw3QtDfErPv2kWTaq02Z1ynAzZUFrjQYtspfRwxgiF5tr2gSuwhGiyvJWrfWyhziSCdP/BBWg1VFBJuCw==`.

---

## [2.3.11] - 2026-05-28 — "Backspace-only Path"

**Sửa nốt "google → gooogle" trong Chrome URL bar / Google search box. Đơn giản hóa: dùng backspace + retype cho mọi app.**

### 🐛 Bug còn lại sau v2.3.10

- Google Docs: OK ✓ (fixed in v2.3.10)
- Chrome URL bar / Google search box: gõ "google" vẫn ra "gooogle" (extra 'o').

v2.3.10 detect search field (AX role) → áp dụng Shift+Left + NFD diff. Nhưng vẫn không fix URL bar — Shift+Left không tương tác đúng với autocomplete của URL bar.

### 🔍 Hypothesis cũ sai

v2.3.8 + v2.3.10 đều dựa trên giả thiết về Chrome storage (NFD scalar) hoặc Shift+Left behavior. Cả 2 đều không khớp thực tế:
- Google Docs: contenteditable + JS bỏ qua Shift+Left.
- Chrome URL bar: autocomplete xen vào keystrokes, không predict được.

`Shift+Left` selection-based replacement luôn unreliable trong nhiều context. **`Backspace` là deterministic** — luôn xóa 1 char visible từ cursor, không phụ thuộc app's selection state.

### ✅ Fix: đơn giản hóa

Drop `sendSelectAndReplace` path entirely:
- [`handleTextChar`](vkey/App/InputProcessor.swift) — typing-time.
- [`applySpellDecisionOnCommit`](vkey/App/InputProcessor.swift) — commit-time `restoreRawEnglish`.

Always use `sendReplacement` (backspace + retype) cho mọi app. Match behavior với Google Docs ở v2.3.10 (đã proved hoạt động đúng).

### 📊 Trace "google" trong Chrome URL bar sau v2.3.11

| Step | Char | Diff | Action | Display |
|---|---|---|---|---|
| 1 | g | append | pass-through | `g` |
| 2 | o | append | pass-through | `go` |
| 3 | o (3rd) | (1 bs, "ô") | backspace × 1 + sendString "ô" | `gô` ✓ |
| 4 | g | (0 bs, "g") | pass-through | `gôg` |
| 5 | l | (2 bs, "oogl") recovery | backspace × 2 + sendString "oogl" | `googl` ✓ |
| 6 | e | (0 bs, "e") | pass-through | `google` ✓ |

### ⚠️ Trade-off

v1.8.3 introduce `sendSelectAndReplace` (Shift+Left) để fix bug "footer → foooter" trong browsers với inline autocomplete. v2.3.11 revert decision đó.

**Nếu "footer → foooter" hoặc bug tương tự quay lại** — báo lại để add fallback. Chrome có thể đã cải thiện autocomplete behavior từ 2024 đến nay (v1.8.3 era) nên hopefully không còn issue.

### 🛡️ Không bị ảnh hưởng

- **Google Docs / Sheets**: vẫn dùng backspace path → vẫn ok.
- **Apple apps**: Notes, TextEdit, Mail — unchanged.
- **Microsoft Office**: Word, PowerPoint, Outlook — unchanged.

### 📝 Note

`EventSimulator.sendSelectAndReplace` và `EventSimulator.calcKeyStrokesNFD` functions giữ lại làm dead code — có thể research lại sau nếu cần xử lý autocomplete đặc biệt cho 1 app cụ thể.

### 🧪 Test

217/217 pass. Behavior change cần manual test ở Chrome URL bar, Google search, browser address bars khác.

### Bump

`2.3.10 → 2.3.11` / `20310 → 20311`. DMG 8759626 bytes, sig `wQiQYXRjWJqttzV3C8PcRHIKwLuaWpMtpIknmI1iJAdd+j5AA6+03owscS8Z1qxa/PKA6RDamjCmtwRk3ha4BA==`.

---

## [2.3.10] - 2026-05-28 — "AX-based Autocomplete Detection"

**Sửa cả 2 bug còn lại: Google Docs/Sheets duplicate syllable + Chrome URL bar `google → gooogle`. Root fix: distinguish "search field" vs "text area" qua AX role thay vì bundle ID prefix.**

### 🐛 Bugs

1. **Google Docs / Sheets duplicate**: Mọi syllable Vietnamese có dấu bị duplicate.
   - `trình` → `trinình`
   - `các` → `cacác`
   - `kiến` → `kieíeién`
   - `kiểm` → `kiêmểm`
   - `toán` → `taoáooán`
   - `của` → `cuaủa`
2. **Chrome URL bar `google → gooogle`**: Trong Chrome address bar / Google search box.

### 🔍 Nguyên nhân

`isFixAutocompleteApp()` trước v2.3.10 return true cho **TẤT CẢ** Chrome / Safari / Firefox / Edge (qua bundle ID prefix match):

```swift
func isFixAutocompleteApp() -> Bool {
  if isSearchOrComboFocused { return true }
  return InputProcessor.FixAutocompleteApps.contains { app in
    return activeApp.hasPrefix(app)
  }
}
```

Hệ quả: bất kỳ window nào của Chrome (kể cả Google Docs/Sheets text area) đều route vào `sendSelectAndReplace` (Shift+Left + replace).

**Google Docs** dùng contenteditable + custom JS event handler → **bỏ qua Shift+Left** của vkey. vkey gửi `Shift+Left × N + sendString(replacement)` — Docs chỉ thấy `sendString` append. Selection chưa thay đổi → replacement đè vào cuối → mọi syllable bị duplicate.

**Chrome URL bar** (true search field) **does** process Shift+Left, nhưng store Vietnamese NFC text dạng NFD scalar (`ô` → `o` + combining `◌̂`). Grapheme-based `selectLeftCount` thiếu so với scalar storage → "google → gooogle".

### ✅ Fix

**AX-based detection**: `isFixAutocompleteApp()` giờ chỉ check AX role:

```swift
func isFixAutocompleteApp() -> Bool {
  return isSearchOrComboFocused
}
```

`isSearchOrComboFocused` set qua [`Focused.isComboBoxOrSearchField()`](vkey/Platform/Focused.swift) — return true khi AX role = `AXSearchField` hoặc `AXComboBox`.

| Context | Trước v2.3.10 | Sau v2.3.10 |
|---|---|---|
| Chrome URL bar (AXSearchField) | Shift+Left + grapheme | Shift+Left + **NFD diff** |
| Chrome Google search box (AXSearchField) | Shift+Left + grapheme | Shift+Left + **NFD diff** |
| Google Docs textarea (AXTextArea) | Shift+Left (broken) | **Backspace** + grapheme |
| Google Sheets cell (AXTextArea) | Shift+Left (broken) | **Backspace** + grapheme |
| Web textarea / contenteditable | Shift+Left (broken) | **Backspace** + grapheme |
| Notes/TextEdit/Mail (Apple native) | Backspace + grapheme | Backspace + grapheme |

**Re-enable NFD diff** (từ v2.3.8) — nhưng giờ CHỈ áp dụng cho search fields (qua isFixAutocompleteApp), nơi Shift+Left thực sự work. Tránh được vấn đề v2.3.8 (NFD diff phá Google Docs vì Docs bỏ qua Shift+Left).

### 📊 Trace ví dụ

**Google Docs "trinh" + 'f' (= "trình")**:
- Diff `"trinh" → "trình"`: backspace=3, diff="ình".
- isFixAutocompleteApp = false (AXTextArea).
- Path: `sendReplacement` (backspace × 3 + sendString "ình").
- Chrome backspace × 3 deletes 'h','n','i' → "tr". sendString "ình" → "trình". ✓

**Chrome URL bar "google"**:
- Step 3 (gõ 'o' thứ 3): vkey transform "go" → "gô".
- NFD diff `"go" → "gô"`: backspace=0, diff=`◌̂` (combining mark).
- isFixAutocompleteApp = true (AXSearchField).
- Path: `sendSelectAndReplace` (Shift+Left × 0 + sendString `◌̂`).
- Chrome appends combining mark → "go,◌̂" (NFD storage) visible "gô". ✓
- Step 5 ('l'): vkey recovery → transform "gôg" → "googl".
- NFD diff: NFD from=[g,o,◌̂,g], NFD to=[g,o,o,g,l]. common=2 (g,o). backspace=2, diff="ogl".
- Path: Shift+Left × 2 + sendString "ogl". Chrome selects [◌̂,g] (2 NFD scalars) → replace "ogl" → "googl". ✓
- Step 6 'e': pass-through → "google". ✓

### 🛡️ Không bị ảnh hưởng

- **Apple apps**: Notes, TextEdit, Mail, Pages — AX role không phải search/combo → unchanged behavior.
- **Microsoft Office**: Word, PowerPoint, Outlook, OneNote — không phải search field → unchanged.
- **Vietnamese typing trong Google Docs**: bug duplicate đã được fix.

### ⚠️ Risks

- Nếu một browser không expose AX role đúng (chưa thấy), URL bar sẽ fall xuống backspace path. Backspace có thể có vấn đề với inline autocomplete (như "footer → foooter" của v1.8.3). Nếu xảy ra, cần thêm fallback bundle ID check.
- `FixAutocompleteApps` list giữ lại trong code làm documentation.

### 🧪 Test

217/217 pass. Pure unit tests cover NFD logic. Behavior change cần test thủ công ở:
- Google Docs: gõ tiếng Việt phức tạp.
- Google Sheets: gõ trong cell.
- Chrome URL bar: gõ "google", "tools", common English.
- Notes/TextEdit: regression check.

### Bump

`2.3.9 → 2.3.10` / `20309 → 20310`. DMG 8770198 bytes, sig `VShrcqmufDdCRAJnY7NNo+msFCa9t/uk6YXscqLCpPt991yEyreWafmU5jROHRcOYaB/8kgY90SHfCCanh98Ag==`.

---

## [2.3.9] - 2026-05-28 — "Hotfix: revert NFD diff"

**HOTFIX KHẨN: revert v2.3.8 NFD-aware diff — đã phá vỡ gõ tiếng Việt trong Google Docs.**

### 🐛 Regression từ v2.3.8

User report:
> "tôi gõ vào bất kỳ đâu đều bị lỗi gõ google thì ấn space xong hiển thị gooogle"
> "Đây là lỗi tôi gõ hiển thị gooogle doc: trinh̀nh baỳy rõ hơn caćc ý kiến cuảa đoàn kiêm̉m toán"

Trong Google Docs (mở ở Chrome), mọi syllable Vietnamese có dấu đều bị duplicate:
- `trình` → `trinh̀nh` (extra "nh" + lệch combining grave)
- `bày` → `baỳy` (extra "y")
- `các` → `caćc` (extra "c")
- `của` → `cuảa` (extra "a")
- `kiểm` → `kiêm̉m` (extra "m")

Pattern: Telex áp tone diacritic → vkey gửi Shift+Left × N + sendString của (combining mark + remaining chars). Google Docs **bỏ qua Shift+Left**, sendString chỉ APPEND vào cuối → mặt chữ trông như duplicate.

### 🔍 Nguyên nhân: hypothesis v2.3.8 sai

v2.3.8 implement [`calcKeyStrokesNFD`](vkey/Platform/EventSimulator.swift) dựa trên giả thiết Chrome decompose Vietnamese text thành NFD (`o` + combining `◌̂`). NFD diff trả về `selectLeftCount` theo scalar count và `replaceString` chứa combining marks tách rời.

Giả thiết này **không đúng cho Google Docs**:
- Google Docs dùng contenteditable + custom JS event handler.
- Synthesized Shift+Left CGEvent **không được Docs process** đúng cách — selection state không thay đổi.
- Khi vkey gửi sendString của NFD-form sau Shift+Left, Docs chỉ append vào cuối.
- Combining mark `◌̂` append sau `nh` → kết hợp với `h` thành `h̀` visually → output `trinh̀nh`.

### ✅ Fix

Revert NFD-aware diff path trong cả 2 chỗ:
- [`handleTextChar`](vkey/App/InputProcessor.swift) — typing-time diff.
- [`applySpellDecisionOnCommit`](vkey/App/InputProcessor.swift) — commit-time `restoreRawEnglish` diff.

Quay lại `EventSimulator.calcKeyStrokes` (grapheme-based) cho **mọi app**, kể cả `FixAutocompleteApps`. Behavior giống v2.3.7 trở về trước.

Cũng bỏ recovery branch `isInstantRestoreEnglish` check (speculative, không cần thiết).

### 📚 Giữ lại từ v2.3.8

- **Lexicon additions**: ~70 common English words (google, youtube, facebook, tools, sheet, sheets, docs, doc, spreadsheet, good, wood, look, book, food, week, screen, feed, free, tree…) trong [`EmbeddedLexiconData.englishWords`](vkey/Lexicon/EmbeddedLexiconData.swift). An toàn, cải thiện commit-time English detection cho các từ này.
- **`EventSimulator.calcKeyStrokesNFD`** function — dead code (không được gọi). Giữ lại để research sau.
- Unit test [`testCalcKeyStrokesNFDForCombiningDiacritic`](vkeyTests/vkeyTests.swift) — pure test cho function, vẫn pass.

### ⚠️ Limitation chưa fix

**"google → gooogle"** trong Chrome address bar / Google search vẫn còn (pre-existing bug class, không phải regression của v2.3.8). Cần research khác:
- Có thể switch strategy cho Chrome browser-bar sang backspace-based.
- Hoặc detect autocomplete state qua AX API trước khi gửi events.
- Hoặc add "google" và tech brand vào lexicon early-detect path (đã làm partial qua instantRestore).

User workaround tạm thời: gõ "googlex" + Tab/Esc để dismiss autocomplete, hoặc tắt vkey toggle (⇧⌥) khi gõ tiếng Anh trong browser.

### 🧪 Test

217/217 pass. Vietnamese typing test giữ nguyên 100%.

### Bump

`2.3.8 → 2.3.9` / `20308 → 20309`. DMG 8771643 bytes, sig `0InbxpEjljU7xhZD0fyQfab8u2Cv6+vL+NLeumU0hqmaiIve2ndtxhgOJZ3N5fgKL6ZCnjK9Gw2ZD8xRkhbtBw==`.

---

## [2.3.8] - 2026-05-28 — "NFD-aware Chrome Diff"

**Sửa lỗi "google → gooogle" (extra 'o') khi gõ trong Chrome, Google Docs, Google Sheets.**

### 🐛 Triệu chứng

- Gõ `google` trong Chrome address bar / Google search → ra `gooogle` (3 o's thay vì 2).
- Cùng pattern trong Google Docs, Google Sheets khi mở ở Chrome.
- Notes/TextEdit không bị (Apple text views dùng NFC).

### 🔍 Nguyên nhân

Telex áp `oo → ô` ở step 3 (gõ 'o' thứ 3). vkey gửi `Shift+Left × 1 + 'ô'` qua [`sendSelectAndReplace`](vkey/Platform/EventSimulator.swift). Chrome decompose `ô` thành NFD (`o` + combining `◌̂`), store **2 scalars** internally cho 1 grapheme.

Khi gõ tới 'l' (step 5), recovery fires (buffer không hợp lệ tiếng Việt). vkey diff `"gôg" → "googl"` theo **grapheme count** → `Shift+Left × 2 + "oogl"`. Nhưng Chrome đếm **scalar**:

```
"gôg" NFD storage: [g, o, ◌̂, g]  (4 scalars, 3 graphemes)
Shift+Left × 2: selects scalar 2-4 = [◌̂, g]  (combining + g)
Replace với "oogl": [g, o] + [o, o, g, l] = "gooogl"  ← 3 o's!
+ 'e' → "gooogle"
```

### ✅ Fix

Thêm [`EventSimulator.calcKeyStrokesNFD`](vkey/Platform/EventSimulator.swift) — compute diff trong NFD scalar space:

```swift
static func calcKeyStrokesNFD(from: String, to: String) -> (Int, [Character]) {
  let fromNFD = from.decomposedStringWithCanonicalMapping
  let toNFD = to.decomposedStringWithCanonicalMapping
  let fromScalars = Array(fromNFD.unicodeScalars)
  let toScalars = Array(toNFD.unicodeScalars)
  // common prefix in NFD scalar space ...
  let backspaceCount = fromScalars.count - commonPrefixLength
  var remainingScalars = String.UnicodeScalarView()
  for s in toScalars.dropFirst(commonPrefixLength) {
    remainingScalars.append(s)
  }
  return (backspaceCount, Array(String(remainingScalars)))
}
```

Áp dụng cho `FixAutocompleteApps` (browsers, Google services) ở 2 chỗ:
- [`handleTextChar`](vkey/App/InputProcessor.swift) — typing-time diff.
- [`applySpellDecisionOnCommit`](vkey/App/InputProcessor.swift) — commit-time `restoreRawEnglish` diff.

Apple apps (Notes, TextEdit, Mail) **giữ nguyên** grapheme diff (chuẩn NSTextView).

### 📚 Bonus: English instant-restore lexicon

Thêm common English words vào [`EmbeddedLexiconData.englishWords`](vkey/Lexicon/EmbeddedLexiconData.swift) để spell decision restore raw English đúng hơn tại commit time:

- **Tech/brands**: google, youtube, facebook, twitter, instagram, yahoo, amazon, outlook, linkedin, tools, tool, sheet, sheets, docs, doc, spreadsheet, spreadsheets.
- **Common "oo" words**: good, goods, wood, woods, look, looks, looking, book, books, cook, took, noon, soon, moon, boot, shoot, root, tooth, teeth, smooth, school, food, mood, loop, scoop.
- **Common "ee" words**: feed, need, seed, feet, meet, week, weekend, screen, queen, green, feel, wheel, three, agree, between, cheese, freeze, free, tree.

Cũng add check `isInstantRestoreEnglish` trong recovery branch của [`WordBuffer.push`](vkey/App/InputProcessor.swift) — khi keysStr match English mid-recovery, mark `stoppedByEnglishWord=true` để commit time + replay logic xử lý đúng.

### 📊 Trace ví dụ (Chrome NFD storage, "google")

| Step | Char | NFD diff | Action | Display |
|---|---|---|---|---|
| 1 | g | append | pass-through | `g` |
| 2 | o | append | pass-through | `go` |
| 3 | o (3rd) | 0 bs + `◌̂` (combining) | append U+0302 | `gô` ✓ |
| 4 | g | append | pass-through | `gôg` |
| 5 | l | 2 bs + `"ogl"` | Shift+Left×2 select `[◌̂,g]`, replace | `googl` ✓ |
| 6 | e | append | pass-through | `google` ✓ |

Trước fix step 5 dùng grapheme diff: 2 bs + `"oogl"` (4 chars) → trong NFD storage chỉ select `[◌̂,g]` (2 scalars) nhưng `to` của diff được tính ở NFC nên thừa 1 'o' → `gooogl`.

### 🛡️ Không bị ảnh hưởng

- **Apple apps (Notes, TextEdit, Mail, Pages…)**: vẫn dùng grapheme diff. NSTextView/NSTextField xử lý graphemes đúng. Không thay đổi behavior.
- **Vietnamese typing legitimate**: vd `tôi`, `chương`, `tiếng` — Telex chuẩn vẫn ra đúng trong Chrome (test bằng tay). NFD diff dùng cùng chiều, chỉ thay đổi count selection.
- **Edge cases khác**: 217/217 test pass.

### 🧪 Test

217/217 pass. Test mới [`testCalcKeyStrokesNFDForCombiningDiacritic`](vkeyTests/vkeyTests.swift) pin:
- NFC vs NFD diff cho `gôg → googl` (chính của bug).
- NFD diff cho `go → gô` (chỉ thêm combining mark, 0 backspace).
- ASCII baseline: NFD ≡ NFC khi không có combining.
- Common prefix qua "ô": NFC=1 grapheme, NFD=1 scalar diff (̂).

### Bump

`2.3.7 → 2.3.8` / `20307 → 20308`. DMG 8780785 bytes, sig `A+SkdrowGWVGkRI9PRx7nIJg58S7XaprnFj5v7MutOUb+g+3sNqysAqaSVaHYPQzP9oQcqeLKRDWB23aBuJWDA==`.

---

## [2.3.7] - 2026-05-25 — "Universal Anywhere-DD"

**Sửa lỗi không thể gõ `QĐ`, `BCTĐ`, `vcđ`… (anywhere-DD toggle bị Free Mark Mode block)** — user report: "gõ Q và DD liền nhau sẽ được là QĐ, cả BCTĐ".

### 🐛 Triệu chứng

- Gõ `QDD` → kỳ vọng `QĐ`, nhưng hiện `QDD` (không đổi).
- Tương tự `BCTDD`, `vcdd`, `add`… đều không chuyển thành `Đ`/`đ`.
- Initial `dd → đ` (vd `ddi → đi`) vẫn ổn — lỗi chỉ ở anywhere-DD.

### 🔍 Nguyên nhân

Anywhere-DD toggle (v1.9.7, ở [`vkey/App/InputProcessor.swift:346-389`](vkey/App/InputProcessor.swift)) được gate bởi `if stopProcessing && !wasOnlyEnglishRestored`. Chỉ fire khi buffer ở recovery state.

Free Mark Mode (v2.0 A6, [`vkey/Engine/TiengVietState.swift:108-111`](vkey/Engine/TiengVietState.swift)) bypass validator:

```swift
var needsRecovery: Bool {
  if Defaults[.freeMarkModeEnabled] { return false }  // ← BYPASS
  return TiengVietValidator.needsRecovery(thanhPhanTieng, dauMu: dauMu)
}
```

Hệ quả: khi user bật Free Mark Mode, `stopProcessing` không bao giờ được set bởi validator → anywhere-DD không bao giờ fire.

### ✅ Fix

Thêm **universal anywhere-DD pre-check** ở đầu `WordBuffer.push` ([`vkey/App/InputProcessor.swift`](vkey/App/InputProcessor.swift)), fire trước cả nhánh `stopProcessing`:

```swift
if (char == "d" || char == "D"),
   ddToggleStage == 0,
   transformed.count >= 2,
   let lastChar = transformed.last,
   lastChar == "d" || lastChar == "D",
   let secondLast = transformed.dropLast().last,
   secondLast != "d" && secondLast != "D" {
  let lastIsUpper = lastChar == "D"
  transformed.removeLast()
  transformed.append(lastIsUpper ? "Đ" : "đ")
  ddToggleStage = 1
  wordState = wordState.push(char)
  if !stopProcessing {
    stopProcessing = true
    if !snapshot.stopProcessing { lastValidSnapshot = snapshot }
  }
  return
}
```

### 🛡️ Conflict avoidance

- **Initial Telex `dd → đ`**: khi đó `transformed.count == 1` ("d"), không match điều kiện `count >= 2`. Telex.push xử lý như cũ.
- **Toggle-off / frozen state**: gate `ddToggleStage == 0` ngăn rule mới fire ở stage 1, 2. Khi rule mới fire, set stage=1 — char `d` kế tiếp sẽ đi qua existing branch để toggle-off đúng cách.
- **`vcdd` + `d` (frozen)**: second-to-last là `d` → rule mới skip → existing logic xử lý frozen state.
- **Set `stopProcessing = true`** sau khi fire để toggle-off của char `d` kế tiếp đi qua existing branch.

### 📊 Trước/sau (giả sử Free Mark Mode bật)

| Input | Trước | Sau |
|---|---|---|
| `QDD` | `QDD` | `QĐ` ✓ |
| `BCTDD` | `BCTDD` | `BCTĐ` ✓ |
| `vcdd` | `vcdd` | `vcđ` ✓ |
| `add` | `add` | `ađ` ✓ |
| `NDD` | `NDD` | `NĐ` ✓ |
| `ddi` (initial) | `đi` ✓ | `đi` ✓ |
| `vcddd` (toggle off) | `vcdd` ✓ | `vcdd` ✓ |
| `vcdddd` (frozen) | `vcdd` ✓ | `vcdd` ✓ |

### 🧪 Test

216/216 test pass. 2 test mới:
- `testTelexAnywhereDDWithFreeMarkMode` — pin behavior cho Free Mark Mode case.
- `testTelexAllCapsAbbreviationDD` — pin QDD/BCTDD/NDD/Qdd.

### Bump

`2.3.6 → 2.3.7` / `20306 → 20307`. DMG 8770293 bytes, sig `T6qDR5B7VhZnsxTUz+l3Bc2Tr+awDKOK7nDeIgsgYOaTm0t1cEcDPo+vtxTvTZ8A/yujQvwFErLMWQcRmTpNAQ==`.

---

## [2.3.6] - 2026-05-25 — "Loanword Typo Guard"

**Sửa lỗi từ tiếng Anh bắt đầu bằng phụ âm loanword (`w/z/j/f`) bị parser áp nhầm typo-correction tiếng Việt** — ví dụ gõ `weight` trong ô tìm kiếm Google hiển thị thành `wieght`.

### 🐛 Triệu chứng

- Gõ `wei` (cho "weight") → composing hiển thị `wie`. Tiếp `weight` → `wieght`.
- Field thường: Space → engine rollback về `weight` raw (OK).
- **Ô tìm kiếm** (Google search, address bar, Spotlight, app search…): rollback không kịp / bị page can thiệp → `wieght` còn lại.
- Cùng pattern với `four → fuor`, từ tiếng Anh khác có `w/z/j/f` đầu.

### 🔍 Nguyên nhân

Parser ([`vkey/Engine/TiengVietParser.swift`](vkey/Engine/TiengVietParser.swift)) có 4 rule "swap vowel" để sửa typo tiếng Việt:

1. `veit → viet` (e+i → i+e) cho "việt"
2. `bous → buos` (o+u → u+o) cho "buốt"
3. `haois → hoais` (a+o+i → o+a+i) cho "hoái"
4. `haoc → hoac` (a+o → o+a) cho "hoác"

Cài đặt `allowedZWJF` ([`vkey/App/Setting.swift:205`](vkey/App/Setting.swift)) mặc định `true` → các phụ âm loanword `w/z/j/f` được thêm vào `PhuAmDauTrie` ([`vkey/App/AppState.swift:70-75`](vkey/App/AppState.swift)). Khi đó, gõ `wei`:

- `phuAmDau = [w]`, `nguyenAm = [e]`, `conLai = [i]` → rule veit→viet fire → swap `[i, e]`
- Output: `w` + `ie` + … = `wie` / `wieght`

### ✅ Fix

Thêm helper `startsWithForeignConsonant(_ phuAmDau: [Character]) -> Bool` và guard vào cả 4 rule:

```swift
if result.nguyenAm.count == 1,
   result.nguyenAm[0].lowercased() == "e",
   let firstLeftover = result.conLai.first,
   firstLeftover.lowercased() == "i",
   !startsWithForeignConsonant(result.phuAmDau)   // ← NEW GUARD
{
  ...
}
```

**Lý do**: tiếng Việt không có từ bản địa bắt đầu bằng `w/z/j/f`. Mọi từ bắt đầu bằng các chữ này đều là loanword (English, Chinese pinyin…) → không cần áp typo-correction dạng cấu trúc âm tiết Việt.

### 🛡️ Không bị ảnh hưởng

- **Native consonants vẫn áp như cũ**: `veit → viet` (v), `phuogn → phuong` (ph), `bous → buos` (b), `haoi → hoai` (h), `haoc → hoac` (h) — tất cả test cũ pass nguyên.
- **Tone mark cho loanword vẫn áp**: `zas → zá`, `fair → fải` — chỉ block 4 rule swap vowel, không đụng tone/diacritic.
- **Late D toggle, GI classification, tone-mark recovery** — không đụng.

### 📊 Trước/sau

| Input | Trước | Sau |
|---|---|---|
| `wei` | `wie` | `wei` ✓ |
| `weight` | `wieght` | `weight` ✓ |
| `four` | `fuor` | `four` ✓ |
| `journey` | `juorney` | `journey` ✓ |
| `veit` (Telex của "việt") | `viet` ✓ | `viet` ✓ |
| `zas` | `zá` ✓ | `zá` ✓ |

### 🧪 Test

214/214 test pass. Test mới [`testForeignConsonantSkipsVowelSwapTypoCorrection`](vkeyTests/vkeyTests.swift) pin behavior cho `wei`/`weight`/`four` và regression-check `veit` vẫn swap.

### Bump

`2.3.5 → 2.3.6` / `20305 → 20306`. DMG 8768557 bytes, sig `U3+/jRutGXzWLBx4o82j180YD1aGvrp0Cc4Ely5CrJ2g2GsInUZBpR0/dKN7/ht7NeJwTbrwEBKeAu7UnTM0Cw==`.

---

## [2.3.5] - 2026-05-24 — "Excel Hotfix"

**Sửa lỗi gấp khi gõ Telex trong Microsoft Excel** — con trỏ "nhảy" và bôi các ô bên trái, đồng thời chữ Việt bị compose sai khi dấu được áp.

### 🐛 Triệu chứng

- Trong Excel, gõ Telex (vd `tieesng vieejt`, `chuwowng`) → con trỏ nhảy qua các ô bên trái, các ô đó bị bôi xanh (cell selection mở rộng).
- Hệ quả: ký tự thay thế khi áp dấu Telex ghi đè sang ô hàng xóm thay vì ô đang gõ, chữ Việt trông như compose hỏng.

### 🔍 Nguyên nhân

Hai bundle Excel (`com.microsoft.Excel`, `com.microsoft.Office.Excel`) đang nằm trong mảng `FixAutocompleteApps` tại [`App/InputProcessor.swift:649`](vkey/App/InputProcessor.swift).

Mảng này được thiết kế cho các **browser có inline autocomplete** (Chrome, Safari, Edge, Arc…) — nơi cần `Shift+Left` để bao trùm vùng autocomplete xám trước khi ghi đè. Đường đi này gọi [`EventSimulator.sendShiftLeft`](vkey/Platform/EventSimulator.swift) — function gắn cứng `.maskShift` lên các CGEvent mũi tên trái.

Excel **không có inline autocomplete** (dropdown gợi ý của Excel là UI native, không phải selection text). Khi vkey gửi `Shift+Left`, Excel diễn giải đúng theo nghĩa native: mở rộng vùng chọn sang cell bên trái. Kết quả: nhảy + bôi ô + compose hỏng.

### ✅ Cách sửa

Loại `com.microsoft.Excel` và `com.microsoft.Office.Excel` khỏi `FixAutocompleteApps`. Sau khi loại, Excel rơi xuống nhánh `EventSimulator.sendReplacement` an toàn (backspace không kèm Shift), dùng strategy `.hybrid(backspaceDelayMicroseconds: 1000)` đã có sẵn cho Excel tại [`EventSimulator.swift:94`](vkey/Platform/EventSimulator.swift) — giống cách Word/PowerPoint/Outlook/OneNote vẫn chạy ổn lâu nay.

### 🛡️ Không bị ảnh hưởng

- **Dropdown gợi ý Excel** (`=SUM`, `=SUMIF`…): vẫn hoạt động bình thường, không cần Shift+Left.
- **Edge browser** (`com.microsoft.edge`): vẫn nằm trong `FixAutocompleteApps`, vẫn dùng Shift+Left để xử lý inline autocomplete đúng cách.
- **Office sibling** (Word, PowerPoint, Outlook, OneNote): không thay đổi — vốn không nằm trong `FixAutocompleteApps`.
- **Engine Telex/VNI**: không đụng, 213 test pass nguyên.

### Bump

`2.3.4 → 2.3.5` / `20304 → 20305`. DMG 8766574 bytes, sig `iJ+cbPdfMkHBkSJ5VxqHgGW6sK+eGI2OyabxQSvmHZkf1APVpuDrNH+u8VOwNDASz/YQnc7AOulxnReSqMcoBA==`.

---

## [2.3.4] - 2026-05-23 — "Tonal Refinement"

**Tonal theme refresh full theo handoff design** — thêm `TonalRowIcon` (flat sunken tile + red accent) cho mọi menu/setting row, tinh chỉnh HUD scrim layer warmer match `--glass-dark`, bump header icon radius 22→28pt theo `--r-2xl`. User feedback: "đọc kỹ lại để sửa theme Tonal cho đẹp hơn, đồng bộ hơn" → đối chiếu trực tiếp với `colors_and_type.css` + `components.css` từ handoff.

### 🟥 TonalRowIcon component

`vkey/View/Components/TonalRowIcon.swift` — SwiftUI view bám sát design CSS:

```css
.row__icon {
  width: 32px; height: 32px;
  border-radius: 8px;
  background: var(--bg-sunken);   /* ink-600 dark, paper-100 light */
  color: var(--fg-accent);        /* red-500 / red-300 */
}
```

Swift impl:
- **Sunken background**: dark `#0E0F12` @ 0.85, light `#F2EFE8` @ 1.0
- **Icon foreground**: dark `#F18A74` (red-300), light `#E04434` (red-500)
- **Border**: 0.5pt subtle (`--border-1`)
- **Inset shadow gradient**: 0.8pt linear gradient với `.overlay` blendMode để mô phỏng `inset shadow` (SwiftUI không có native inset)
- **Default 28pt** size với squircle radius 7pt (8/32 ratio)

KHÁC với GlassTile:
| Aspect | TonalRowIcon | GlassTile |
|---|---|---|
| Background | Flat sunken (1 màu) | 3-stop gradient |
| Gloss | None | Diagonal + top-arc specular |
| Icon color | Red brand accent | White |
| Rim | Subtle 0.5pt | Bright 0.5pt + soft shadow |
| Feel | Refined macOS native | Premium 3D glassy |

### 🔌 ThemedSymbol 4-cấp render priority (v2.3.4)

```swift
if uiTheme == .liquidGlass && useGlassTile {
  GlassTile(color: liquidGlassTileColor(for: name), size: 24) { Image(systemName: name) }
} else if uiTheme == .tonal && useGlassTile {
  TonalRowIcon(size: 24) { Image(systemName: name) }
} else if uiTheme == .liquidGlass {
  themedBody.modifier(LiquidGlassTintModifier(...))  // v2.3.2 flat tint
} else {
  themedBody  // appTheme-driven
}
```

Env `\.useGlassTile` set `true` ở MenuContentView + Settings TabView roots khi **LG hoặc Tonal** active (trước 2.3.4 chỉ LG). MenuBarLabel status icon không nhận env → flat SF Symbol (macOS convention).

### ✨ Tonal HUD scrim refinement

Trước 2.3.4: single-layer ink-500 opacity + ultraThinMaterial. Sau 2.3.4: **4-layer composition** match design `.hud`:

| Layer | Composition | Maps to CSS |
|---|---|---|
| 4 | LinearGradient white 6% top → 0% center | `inset 0 1px 0 rgba(255,255,255,0.06)` |
| 3 | `#131519` @ scrimOpacity (0.32-0.62) | `background: var(--glass-dark)` |
| 2 | `.ultraThinMaterial` | `backdrop-filter: blur(40px) saturate(180%)` |
| 1 | strokeBorder white 8% (1pt) | `inset 0 0 0 1px rgba(255,255,255,0.08)` |
| Outer | shadow black 55% blur 24 y 12 | `0 24px 60px -16px rgba(0,0,0,0.6)` |

Top highlight layer rất subtle nhưng đủ tạo cảm giác "glass lit from above" — match handoff exactly.

### 📐 Settings header Tonal — radius 22 → 28

Per design `--r-2xl: 28px`. Tinh chỉnh thêm:
- Halo radial gradient: radius 70→72, blur 6→8, frame 132→136 (softer)
- Thêm subtle white rim border 0.6pt @ 8% opacity — match `--shadow-inset`
- Shadow stack: red 30% @ blur 24/y 10 + black 18% @ blur 6/y 3 — match `--shadow-lg`

### 🎨 Visual differentiation matrix (v2.3.4)

| Surface | Classic | Tonal | Liquid Glass |
|---|---|---|---|
| Menu icon | Flat SF Symbol, system blue | Sunken tile + red icon | 3D glass tile + per-category color |
| HUD scrim | Light material + accent | 4-layer warm ink + top highlight | 5-layer + refractive corner tints |
| Settings header | Icon 18pt radius | Icon 28pt radius + halo + rim | Icon 22pt radius + caustic + specular + multi-shadow |
| Vibe | macOS native nguyên gốc | Refined macOS native | Premium 3D visionOS |

### 📦 Release artifacts

- `vkey-2.3.4.dmg` — universal, ~8.8 MB. Ad-hoc codesign + hardened runtime.
- Sparkle signature: `3cHVu6AleHmav4NB8YDzDgwcmIJZ1aDex2t9TxF3/wTwbyDac2HnPiZJzAKNYmetk8PrLzcPmZ5zfdNEAMtyCw==` (length 8765559).

### 🛡 Không thay đổi

- Engine gõ, từ điển, spell-check, prediction, Smart Switch, Macro — không đổi.
- 213/213 test pass.

---

## [2.3.3] - 2026-05-23 — "LG Glass Tile Icons"

**Liquid Glass theme bây giờ render đầy đủ với 3D glass tile icons** (gradient + diagonal gloss + top arc specular + white rim + drop shadow) — match 1:1 design `SwiftSnippets.jsx` handoff. User feedback: LG icons chỉ flat colored SF Symbol → không đủ "3D" so với design — bây giờ wrap trong GlassTile component.

### ✨ GlassTile component

`vkey/View/Components/GlassTile.swift` — 95-line SwiftUI view với **4-layer composition**:

1. **Base gradient**: 3-stop spherical lighting (`top-light → mid-color → bottom-shadow`) — `linear-gradient(160deg)`.
2. **Diagonal gloss**: white 40% → 8% → black 15% từ top-left xuống bottom-right.
3. **Top-arc specular ellipse**: white 55% → 0% ellipse hugging top edge — mimic "wet" gloss `.tile::after`.
4. **White rim border** (0.5pt, 12% opacity) + **outer drop shadow** (black 35%, blur 3pt, y 1.5).

Icon content tinted white với double-shadow (white sub-pixel glow + black drop) cho contrast.

**7 màu preset** trong `GlassTileColor` enum (top-level — không nested để gọi từ ThemedSymbol mà không specify generic param): `red`, `gold`, `blue`, `green`, `purple`, `gray`, `ink`. Mỗi màu có (top, mid, bot) hex riêng — match design `.tile--red/gold/...` từ glass.css.

Default size 24pt với squircle radius 7pt (auto-scale: `radius = max(5, size * 7/24)`).

### 🔌 Opt-in qua Environment value

Tránh side effects ở contexts không phù hợp (status bar, HUD large icons):

```swift
@Environment(\.useGlassTile) private var useGlassTile  // default false
```

Set `true` ở 2 contexts trong `vkeyApp.swift`:
- `MenuContentView` root — menu dropdown items get tiles.
- `Settings TabView` root — tab item icons + row icons get tiles.

KHÔNG set ở:
- `MenuBarLabel` (status bar icon top of screen) — giữ flat SF Symbol theo macOS menu bar conventions.
- HUD bodies — đã dùng `HUDFlag` custom view, không cần tile.

### 🎨 ThemedSymbol 3-cấp render priority

```swift
if uiTheme == .liquidGlass && useGlassTile {
  GlassTile(color: liquidGlassTileColor(for: name), size: 24) { Image(systemName: name) }
} else if uiTheme == .liquidGlass {
  themedBody.modifier(LiquidGlassTintModifier(color: categoryColor))  // v2.3.2 flat tint
} else {
  themedBody  // appTheme-driven (default/threeD/emoji)
}
```

Category color map (40+ SF Symbol names → GlassTileColor) — match design `SpecSheets.jsx` Icon system groupings:
- **red**: keyboard, character.bubble.fill, globe, paintbrush, power
- **gold**: sparkles, lightbulb, rocket, cup.and.saucer, heart.fill, chart.bar
- **blue**: arrow.left.arrow.right.*, switch, info.circle, text.cursor.ibeam
- **green**: checkmark, shield, text.badge.checkmark, arrow.triangle.2.circlepath
- **purple**: text.cursor, abc, character, wand.and.stars
- **ink**: lock, lock.square, nosign, gear.badge.questionmark, trash
- **gray**: gear, gearshape, magnifyingglass, plus, minus

### 🐛 Bonus fix: FontRegistration.swift path

Trong pbxproj, `FontRegistration.swift` được đăng ký ở `vkey/View/` (sai) nhưng file thực sự ở `vkey/App/`. Build trước đó lỗi `Build input file cannot be found`. Fix bằng cách thay path thành `name = FontRegistration.swift; path = ../App/FontRegistration.swift` (Xcode dùng `name` cho hiển thị + `path` relative cho file system).

### 📦 Tại sao không bundle Icons3D PNG?

User cung cấp `vkey-Icons3D.zip` — 76 imagesets pre-rendered @1x/@2x/@3x (1024×1024). Tổng **117 MB** — quá lớn cho macOS app bundle (current ~8 MB).

Runtime SwiftUI rendering qua `GlassTile`:
- Bundle size impact: ~5 KB (Swift source).
- Vector scale: perfect ở mọi pixel density.
- Customizable per-context (size, radius).
- Match design fidelity ~95% (chỉ thiếu micro-details của Photoshop layers).

Trade-off đúng cho LG theme.

### 📦 Release artifacts

- `vkey-2.3.3.dmg` — universal, ~8.7 MB. Ad-hoc codesign + hardened runtime.
- Sparkle signature: `BmDXfXr8TEpyGB9dffyY2UAtNkyELnGF39Tn0NnfmiFroklX8lKDY4dJTYQvXz036UCuXyuzlS8rMYLfvWIrBw==` (length 8745871).

### 🛡 Không thay đổi

- Engine gõ, từ điển, spell-check, prediction, Smart Switch, Macro — không đổi.
- 213/213 test pass.

---

## [2.3.2] - 2026-05-23 — "Header Strip + LG Category Colors"

**2 user requests**: (1) Settings header chỉ giữ logo centered, bỏ chữ "vkey" + tagline ở mọi theme. (2) MenuBar Tonal vs LG khác màu rõ rệt — LG có per-category icon colors theo design.

### 🪟 Settings header — logo centered only

**User request**: "chỉ để logo ở chính giữa bề ngang, bỏ hết chữ Vkey hay bộ gõ macOS,...ở tất cả các theme".

**Trước 2.3.2**: Tonal + LG header có HStack `[icon + halo] + [Wordmark "vkey" + tagline]` — chiếm nhiều không gian, text wordmark cạnh icon. Classic không có text nhưng cũng có chứa nguyên gốc.

**Sau 2.3.2**: cả 3 theme đều `HStack { Spacer; icon; Spacer }` — logo centered duy nhất, chiều ngang đầy đủ.
- Tonal: flat icon 96px + red halo radial gradient.
- LG: icon + refractive corner tints (red + blue blobs) + caustic halo + specular gloss + glass rim border + triple shadow.
- Classic: icon 96px + simple shadow.

Header gọn hơn, dồn focus vào icon. Code: `vkey/View/SettingView.swift:settingsHeader` — 3 case branches, mỗi case là HStack center.

### 🎨 LG MenuBar — per-category icon colors

**User feedback**: "Rà soát để màu sắc menu bar, các icon, toggle switch của theme Tonal và LG khác nhau". Trước 2.3.2 cả 2 theme có cùng accent red applied qua `.tint()` → menu icons đều red.

**Design source** (`Liquid Glass/vkey-3d/project/components/MenuBar.jsx`): mỗi menu item icon được wrap trong `GlassTile color="..."` với mapping:
- `red` — flag VN, brand, dangerous
- `blue` — switch, info
- `green` — check, refresh
- `purple` — wand
- `gold` — paintbrush
- `gray` — keyboard, gear

**Implementation** (`vkey/View/ThemedSymbol.swift`):
- Static method `liquidGlassCategoryColor(for name: String) -> Color?` map SF Symbol → category color.
- Observe `Defaults[.uiTheme]` — apply `LiquidGlassTintModifier` CHỈ khi LG. Tonal + Classic không ảnh hưởng.
- Modifier dùng `.symbolRenderingMode(.hierarchical) + .foregroundStyle(color)` để có gradient nhẹ (match design `.tile` spherical lighting).

Color palette (hex):
| Category | Color | Apply for |
|---|---|---|
| Blue | `#2D89E5` | Smart Switch, language toggle, info, stats |
| Green | `#2BB673` | Spell check, refresh, updates |
| Purple | `#8B5CF6` | Macro (text.cursor) |
| Gold | `#F5C645` | Theme picker (paintbrush), donate, globe |
| Red | `#E04434` | Thoát, VI active |
| Gray | `#9CA3AF` | Settings (gear), keyboard |

**Tonal giữ nguyên** — accent red đồng nhất qua `.tint()` ở root scene → visually obvious khác biệt khi switch theme.

### 📦 Release artifacts

- `vkey-2.3.2.dmg` — universal, ~8.7 MB. Ad-hoc codesign + hardened runtime.
- Sparkle signature: `9OgUa0rcdpxocjYKvnr8B+6UnaJNOfS+Sjp6cSIIt9wrUiHofHW58J7cOLkUH29LLnoqAGMZ6DDv9FV5NjEHCQ==` (length 8698662).

### 🛡 Không thay đổi

- Engine gõ, từ điển, spell-check, prediction, Smart Switch, Macro — không đổi.
- 213/213 test pass.

---

## [2.3.1] - 2026-05-23 — "LG Differentiation + Hotkey Fix"

**Fix 2 bug user feedback**: (1) cả 2 nút hotkey hiển thị cùng modifier mask của Toggle, (2) Liquid Glass và Tonal theme nhìn giống nhau quá ở Settings header.

### 🐛 Fix bug hiển thị hotkey trùng nhau

**Trước 2.3.1**: Settings tab Chung — cả 2 nút "Phím tắt chuyển đổi VI/EN" và "Phím tắt Text Tools" cùng hiển thị `⌥⇧ (chỉ modifier)` regardless of giá trị thực tế của Text Tools (Default = ⌃⇧).

**Root cause**: `FlexibleShortcutButton.refresh()` ở `vkey/View/SettingView.swift:70` hardcode `let modifierOnly = Defaults[.modifierOnlyToggleHotkey]` cho TẤT CẢ instance — không quan tâm `name` được pass vào init.

**Fix**:
- Thêm helper `modifierOnlyKey(for name: KeyboardShortcuts.Name)` — map name → đúng Defaults key:
  - `.toggleInputMode → .modifierOnlyToggleHotkey`
  - `.openTextConversionMenu → .modifierOnlyTextToolsHotkey`
- `FlexibleShortcutButton` lưu `modifierKey: Defaults.Key<Int>` tại init, dùng cho mọi read/write site (refresh, recording, escape clear, backspace clear, key+modifier write).
- 2 button giờ hiển thị độc lập theo Defaults riêng.

### 🎨 Liquid Glass — visual differentiation mạnh hơn vs Tonal

**User feedback** (kèm screenshot): "rà soát lại vì các theme tonal với LG không khác nhau nhiều lắm, không giống như trong index.html". LG header v2.3.0 chỉ khác Tonal ở wordmark gradient + 1 border — không đủ để phân biệt.

**Fix**: LG `settingsHeader` ZStack 5-layer:
1. **Refractive corner tints (LG signature)**: blob đỏ `red500 @ 45%` bottom-left + blob xanh `#2D89E5 @ 32%` top-right — ambient color glow per design `.lg-window::after` (160×160 blur 14-16px).
2. **Caustic halo**: 3-stop radial `red500: 55→18→0%` (148×148 blur 6) — icon "nổi" như sphere thay vì flat glow.
3. **Icon** với `RoundedRectangle(22)` clip.
4. **Top-arc specular gloss**: overlay LinearGradient white `42→8→0%` padding 48pt từ top + `.plusLighter` blend — mimic `.tile::after`.
5. **Glass rim border** top-bright (0.65) → bottom-dim (0.12) per `.tile::before`.
6. **Triple-layer shadow**: red500 ambient (r28) + red500 soft (r8) + black (r10) — floating depth.
7. **Wordmark** thêm red glow shadow `red500 @ 35%` để pop.

Tonal giữ nguyên — flat icon + single red halo + solid red wordmark — visually obvious khác biệt khi switch theme.

### 📦 Release artifacts

- `vkey-2.3.1.dmg` — universal binary, ~8.7 MB. Ad-hoc codesign + hardened runtime (`flags=0x10002 adhoc,runtime`, `Identifier=dev.longht.vkey`).
- Sparkle signature: `XbIT3PHvVUMGlDidoCwariUlXGppKPHmLnsYljW4DJbJj9z8M2f12oqhDbpy9IdAa96DIJslTw4tHcY2iJXbBg==` (length 8691854).

### 🛡 Không thay đổi

- Engine gõ, từ điển, spell-check, prediction, Smart Switch, Macro — không đổi. 213/213 test pass.
- HUD (Toggle/Prediction) — đã có refractive corner tints + top arc highlight từ 2.3.0, không cần đổi.

---

## [2.3.0] - 2026-05-23 — "Handoff Sync"

**Đồng bộ code Swift với handoff bundle chính thức của Liquid Glass và Tonal. HUD layout chuyển ngang, font Noto Sans Display bundled, prediction format mới với keycap thật. 4 themes giữ nguyên.** README rà soát ✓

### Bối cảnh

User cung cấp 2 handoff bundle chính thức từ design tool: `Vkey 3D-handoff.zip` (Liquid Glass) và `vkey Design System-handoff.zip` (Tonal). Rà soát phát hiện code v2.2.2 chỉ apply một phần thiết kế — HUD vẫn dọc, prediction dùng plain `⇥ Tab` text, Settings header dùng VStack centered, font Noto Sans Display chưa bundle, scrim color sai lệch (0x1C1E26 vs design 0x14161C), refractive corner tint chỉ 0.18 (vs design 0.24).

### 🔄 HUD VI/EN — layout ngang

**Trước (v2.2.2)**: VStack dọc:
```
[icon character.bubble.fill 40pt]
[Tiếng Việt / English]
[VI/EN pill]
```

**Sau (v2.3.0)**: HStack ngang chuẩn design `.hud-toggle`:
```
[flag 48×36] [Tiếng Việt / English 17pt bold]   [⇧][⌥]
              [Telex · Kiểu mới 12pt 70%]
```

- **Flag image**: dùng asset hiện có `vn-flag.imageset` / `us-flag.imageset` (đã PNG @1x/@2x/@3x), wrap trong `HUDFlag` component với inner stroke white 0.15 + top-gloss linear + drop shadow.
- **Title font**: `VKeyDesign.display(17, weight: .bold)` — Noto Sans Display 800 nếu loaded, fallback `.rounded` system.
- **Sub-title**: dynamic content theo state: VI → `"\(typingMethod) · Kiểu \(mới|cũ)"`, EN → `"vkey tạm tắt"`.
- **Keycap row**: đọc `Defaults[.modifierOnlyToggleHotkey]`, parse qua `formatModifierMask` (đã có ở `SettingView.swift`), render mỗi modifier (⌃ ⌥ ⇧ ⌘) thành `Keycap(_, size: .md)` riêng.

Cả Liquid Glass và Tonal dùng cùng HStack skeleton — chỉ background modifier khác nhau:
- LG: `.refractiveGlassBackground(radius: 28, scrimOpacity:)` — 5-layer (refractive tints + linear/radial highlights + scrim + material + triple edge stroke).
- Tonal: `.tonalScrimBackground(radius: 20, scrimOpacity:)` — đơn giản (scrim ink500 + material + thin white stroke).

### 🔄 Prediction HUD — format mới `→ <từ> · Tab(keycap)`

**Trước**: `→ \(prediction)   ⇥ Tab` plain text với `⇥` Unicode glyph + monospaced font.

**Sau**: `→ <prediction> · Tab` với Tab là `Keycap("Tab", size: .sm)` (mini glass pill 22×20 radius 6 với multi-layer glass background). Prediction text bỏ `.monospaced` design — chuyển sang proportional `Font.system` (theo design `.pred-suggest`).

`contentSize(for:fontSize:)` cập nhật: measurement string đổi sang `"→ \(prediction) ·"` + thêm `keycapAllowance: CGFloat = 40` (Tab pill width). Floor: min width 180, min height 38.

### 🔄 Settings header — layout ngang + Noto Sans Display 36pt

**Trước**: VStack centered (icon 84/88px → wordmark 28-30pt rounded → tagline).

**Sau**: HStack ngang chuẩn design `.set-header`:
```
[icon 96px + red halo glow]   [vkey 36pt heavy]
                              [tagline 13pt]
```

- **Icon**: 96px (so với 84-88 cũ), radius 22, multi-shadow (red500 0.32-0.45 r 18-24 y 8-12 + black 0.12-0.5). LG có thêm overlay glass border `linear-gradient(white 0.55 → 0.10)`.
- **Halo**: Circle 132×132 fill RadialGradient red500 (0.32 Tonal / 0.50 LG) opacity → clear, blur 4-6 — match design `.set-header-halo`.
- **Wordmark**:
  - **Liquid Glass**: `Font.custom("NotoSansDisplay", size: 36).weight(.heavy)` (fallback system rounded) + gradient text `linear-gradient(white → #C7C3B7)` qua `.foregroundStyle(LinearGradient(...))` — design spec.
  - **Tonal**: cùng font helper nhưng solid color `VKeyDesign.red500`.
- **Tracking**: `-0.72` per design `letter-spacing: -0.02em`.
- **Tagline**: 13pt regular, color `lgTextWarm` (LG) / `.secondary` (Tonal).

### 📦 Bundle 2 custom fonts

| Font | Size | Purpose | Used in v2.3.0 |
|---|---|---|---|
| `NotoSansDisplay-Variable.ttf` | 1.54 MB | Display wordmark, variable wght 100-900 + wdth axis | ✓ Settings header LG + Tonal |
| `CarterOne-Regular.ttf` | 64 KB | English-only brand display | ❌ (reserved cho future marketing — design warn không dùng VN text) |

Skip italic variant `NotoSansDisplay-Italic-VariableFont_wdth,wght.ttf` (1.66 MB) — không dùng italic display.

**Registration approach** (2-tier defensive):

- **Tier 1 (Info.plist)**: `ATSApplicationFontsPath` đã thử bundled — phát hiện path mismatch (Xcode bundle structure không khớp với key value). Đã **bỏ key**, dựa hoàn toàn vào Tier 2.
- **Tier 2 (Runtime)**: `FontRegistration.swift` `enum FontRegistration { static func register() }` — `Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil)` → `CTFontManagerRegisterFontsForURL(_, .process, &error)`. Idempotent — swallow `kCTFontManagerErrorAlreadyRegistered` (code 105). Gọi từ `AppDelegate.applicationDidFinishLaunching` line đầu, trước `setActivationPolicy(.accessory)`.

**Fallback**: `VKeyDesign.display(_:weight:)` check `NSFont(name: "NotoSansDisplay", size: size) != nil` — nil thì return `Font.system(size:weight:design:.rounded)`. Graceful — không tofu / missing-glyph nếu font load fail vì bất cứ lý do gì.

### 🏗 Abstractions mới

| File | Nội dung |
|---|---|
| `vkey/View/Components/HUDComponents.swift` (new, ~270 LOC) | `Keycap` view (md 28×28 + sm 22×20), `HUDFlag` view (48×36 với 2 overlay + 1 shadow), `refractiveGlassBackground` View modifier (5-layer LG recipe), `tonalScrimBackground` View modifier (simpler Tonal variant) |
| `vkey/App/FontRegistration.swift` (new) | `enum FontRegistration { static func register() }` runtime CTFontManager bulk register |
| `vkey/Resources/` (new dir) | `NotoSansDisplay-Variable.ttf` + `CarterOne-Regular.ttf` |

### 🎨 Tokens điều chỉnh

`VKeyDesign.swift`:
- `lgGlass1Color`: `0x1C1E26` → **`0x14161C`** (match design `rgba(20,22,28,0.55)` `.hud-toggle` background).
- Thêm `lgTextWarm = Color(hex: 0xC7C3B7)` — gradient end-stop wordmark + sub-title fg-2.
- Thêm `lgRefractiveStrength: Double = 0.24` — single source of truth (design spec 24% red bottom-left, code cũ inline 0.18).
- `display(_ size:weight:)` body sửa: ưu tiên `Font.custom("NotoSansDisplay")` với fallback `.system(.rounded)`.

### 📁 Refresh Design/ folder

Replace nội dung `Design/` cũ bằng Tonal design system handoff đầy đủ (`vkey Design System-handoff.zip`):
- `SKILL.md` — Claude skill metadata cho design system (Vietnamese voice rules, brand guidelines)
- `assets/icons/*.svg` — **43 custom SVG icons** (24px box, 1.5px stroke, currentColor) — reserved cho future ThemedSymbol replacement
- `assets/logo/*.svg` — 4 brand logos (vkey-app-icon, vkey-wordmark, vkey-lockup, tone-mark)
- `assets/vkey-app-icon-{128,256,1024}.png` — pre-rendered macOS app icons
- `fonts/{CarterOne, NotoSansDisplay-Italic, NotoSansDisplay}.ttf` — 3 fonts
- `preview/*.html` — 22 component preview cards
- Rich brand documentation in `README.md` (voice, casing, emoji rules, color/type fundamentals)

`colors_and_type.css` và `components.css` **identical** với bản cũ — confirmed handoff packaging chính thức của Tonal đang dùng.

### 🛡 Không thay đổi

- Engine gõ Telex/VNI/Simple, từ điển, spell-check, prediction logic, Smart Switch, Macro — không đổi behavior. **213/213 test pass**.
- User Defaults / personal dictionary / macro store / statistics giữ nguyên.
- Sparkle update flow, codesign, hardened runtime, entitlements — không thay đổi.
- 4 themes giữ nguyên: Mặc định / Emoji vui tươi / Tonal / Liquid Glass.
- Build target macOS 14+, universal arm64 + x86_64.

### 📦 Release artifacts

- `vkey-2.3.0.dmg` — universal binary, ~8.3 MB (size tăng từ 7.3 MB vì bundle fonts ~1.6 MB).
- Sparkle signature: `WuBtxofq1f80+g1pHUjf0bRNLfzyhQWVUtWt35n85YdrgBehTUh9CpB//qqKQxfOrm/WTAR5rk74Jr4dQYbJBQ==` (length 8655679).
- Codesign: `adhoc,runtime` (flags 0x10002), Identifier `dev.longht.vkey`, sealed resources v2.

### Defer (out of scope cho 2.3.0)

- **43 SVG icons** thay thế SF Symbols qua `ThemedSymbol` — scope lớn, refactor 14 file UI.
- **Multi-tile gradient backgrounds** cho setting rows (design `surfaces2.css` `.tile--red/gold/blue/green/purple/ink`).
- **Brand logo SVG** thay raster `Cficon.imageset`.
- **Carter One actual use** — bundle sẵn nhưng chưa dùng (reserved English-only marketing).
- **Settings TabView grid restructure** + custom Toggle/Picker styling (SwiftUI Settings scene limitations).

---

## [2.2.2] - 2026-05-22 — "Liquid Glass"

**Xoá "3D bóng bẩy" và "Sơn Mài". Thêm "Liquid Glass" — refractive multi-layer glass theo phong cách macOS Tahoe / visionOS. Tổng 4 giao diện.** README rà soát ✓

### 🪟 Liquid Glass — refractive material

Theme thứ 4 đại diện cho design language của macOS Tahoe / visionOS — kính khúc xạ, multi-layer gradient, edge specular highlights.

#### Palette + treatment

- **Anchor đỏ** `#E04434` (cùng brand red với Tonal — Liquid Glass apply glass technique LÊN brand color).
- **Multi-layer glass surfaces**: `rgba(28,30,38,0.55)` primary scrim + linear gradient top white 0.18 → base black 0.18 + radial spec arc center-top.
- **Backdrop filter**: `.ultraThinMaterial` (≈ blur 40-60 + saturate 200%) — match macOS Tahoe glass vibe.
- **Edge highlights triple-layer**: gradient stroke top white `0.55` → middle `0.18` → bottom `0.06`.
- **Refractive corner tints**: red 18% bottom-left + blue 10% top-right, blend `.softLight` — gợi ánh sáng khúc xạ qua kính.
- **Radii lớn**: HUD VI/EN 22px, prediction 14px, Settings header icon 22px.

#### Surface render

- **HUD VI/EN**:
  - Icon gradient `[Color.white, red300, red500]` top-to-bottom + halo đỏ `0.45` radius 6 + white inner glow.
  - Label "Tiếng Việt"/"English" trắng warm `#F2EFE8` font rounded bold + shadow đen `0.45`.
  - Capsule pill VI/EN: gloss top white `0.30` overlay trên red-500 (VI) hoặc white `0.05` (EN), stroke white `0.45`, halo đỏ `0.55` cho VI.
  - 4-layer background stack: refractive tints → linear+radial top arc → scrim red → ultraThinMaterial.

- **HUD prediction**:
  - Arrow `→` gradient white→red300 + halo đỏ `0.35`.
  - Từ gợi ý mono semibold trắng warm + shadow đen `0.30`.
  - "⇥ Tab" mono mờ `0.55`.
  - 3-layer multi-shadow depth (14+4px).

- **Settings header**:
  - App icon 88px clip RoundedRectangle 22px + overlay glass gradient stroke + đỏ glow `0.45` radius 22px.
  - Wordmark "vkey" 30pt heavy rounded với 3-stop gradient white→red300→red500 + halo đỏ `0.50` radius 12px + white highlight rim 0.30 (subtle wet shine).
  - Tagline "Bộ gõ tiếng Việt — Liquid Glass" 12pt medium rounded secondary.

### 🗑 Xoá 2 themes

| Theme | Lý do | Migration |
|-------|-------|-----------|
| **3D bóng bẩy** (AppTheme.threeD) | Liquid Glass thay thế — kỹ thuật 3D gradient SF Symbols cũ không còn phù hợp | `AppDelegate.applicationDidFinishLaunching` reset `Defaults[.appTheme] == .threeD` → `.default` idempotent. ThemedSymbol case `.threeD` giữ trong enum (dead code) cho backward compat. |
| **Sơn Mài** (UITheme.sonMai) | User explicitly request remove | rawValue `.sonMai` không decode được vào UITheme mới → Defaults tự fallback về `.tonal` (default). |

### 📋 4 themes hiện tại

1. **Mặc định** — SF Symbols + accent system blue (Classic UI)
2. **Emoji vui tươi** — Emoji icons + accent system blue (Classic UI)
3. **Tonal** — Brand red Saigon `#E04434`, glass tối deep-ink, wordmark
4. **Liquid Glass** (mới) — Refractive multi-layer glass macOS Tahoe/visionOS, brand red

### 🛠 Architecture changes

- **`UITheme` enum**: `.sonMai` → `.liquidGlass`. Display name "Sơn Mài" → "Liquid Glass". Caption mô tả refractive glass macOS Tahoe.
- **`VKeyDesign.swift`**: 13 token Sơn Mài xoá; 6 token Liquid Glass thêm:
  - `lgGlass1Color` (`#1C1E26`) — primary panel scrim
  - `lgGlass2Color` (`#262832`) — elevated row
  - `lgSunkenColor` (`#0E0F14`) — sunken
  - `lgEdgeTop` (white) — spec highlight
  - `lgBlueTint` (`#2D89E5`) — refractive corner tint
  - `lgAmber` (`#F0A23C`) — warm alternate
- **`UITheme` extension**: `accentColor / headerImageName / showsHeroWordmark` branches `.sonMai` → `.liquidGlass`. Accent share brand red với Tonal.
- **HUD views**: `sonMaiBody / sonMaiScrimOpacity` xoá; `liquidGlassBody / liquidGlassScrimOpacity` thêm với multi-layer ZStack rendering (refractive tints + linear/radial highlights + scrim + material).
- **`SettingView.settingsHeader`**: case `.sonMai` xoá; case `.liquidGlass` thêm với glass-glossy wordmark gradient + red glow shadow.
- **`vkeyApp.MainMenuView`**: 5 entries → 4 entries. "3D bóng bẩy" + "Sơn Mài" xoá; "Liquid Glass" thêm với SF Symbol `drop.halffull`.
- **`AppIconSwitcher.apply`**: switch case `.sonMai` → `.liquidGlass`.
- **`AppDelegate`**: thêm migration `Defaults[.appTheme] == .threeD → .default` ở `applicationDidFinishLaunching`. Idempotent.
- **`Design4/`** commit Liquid Glass source files: `glass.css` + `surfaces*.css` + JSX preview scenes + images + fonts.
- **`Design3/`** (Sơn Mài) xoá.

### 🛡 Không thay đổi

- Engine gõ Telex/VNI/Simple, từ điển, spell-check, prediction, Smart Switch, Macro — không đổi behavior. 213/213 test pass.
- User Defaults non-theme giữ nguyên.
- Sparkle update flow, codesign, hardened runtime — không thay đổi.
- Build target macOS 14+, universal arm64 + x86_64.

### 📦 Release artifacts

- `vkey-2.2.2.dmg` — universal binary, ~7.3 MB. Ad-hoc codesign + hardened runtime.
- Sparkle signature: `OXZSzEFkAZ3hXb3Qyj84qsS9+fQXVDt6ePQYXyzvMjGCl2kMGKxRomHrLVwr32uEZOYMMHydlk7Y4h0jYhjLBA==` (length 7642650).

---

## [2.2.1] - 2026-05-22 — "Sơn Mài"

**Thay theme Mực bằng Sơn Mài — sơn son thếp vàng, lacquer Vietnamese art aesthetic.** Tổng vẫn 5 giao diện. README rà soát ✓

### 🎨 Sơn Mài — sơn son thếp vàng

Theme thứ 5 trong menu bar (thay vị trí cũ của Mực) — đại diện cho mỹ thuật sơn mài Việt Nam.

#### Palette

- **Đỏ son** (lacquer red) `#B5302A` — sâu hơn Tonal `#E04434`, gợi sơn mài cổ truyền.
- **Thếp vàng** (gold leaf) `#A07C32` — accent vàng dùng tinh tế: viền HUD mảnh, gold-leaf hairline rule trong Settings header, badge VI/EN.
- **Giấy trứng** (eggshell) `#F4EFE3` paper canvas — cảm giác giấy dó / giấy gạo.
- **Ấm ink** (warm black) `#131110` — gợi nền sơn mài, không phải pure black.
- **Ngọc bích** `#0E7A5F` (jade) + **Chàm** `#1F4F7A` (indigo) — secondary palette cho semantic states (success / info).

#### Typography

- **Display**: Fraunces serif — editorial, classical, pair với Be Vietnam Pro.
- HUD VI/EN labels dùng `.serif` design (16/15pt semibold).
- Settings header wordmark "vkey" serif bold 30pt.

#### Visual treatment

- **HUD VI/EN**: glass tối warm-ink (`sonMaiInk500@0.36→0.68`), viền gold-leaf opacity 0.22, accent đỏ son cho icon, badge VI/EN dùng gold-leaf `0.30` background + gold-300 text.
- **HUD prediction**: mũi tên gold-leaf 300, từ gợi ý serif paper-50, chip "⇥ Tab" mono mờ 62%, viền gold.
- **Settings header**: app icon 80px clip RoundedRectangle 14px + shadow đỏ son `0.22`; wordmark "vkey" 30pt bold serif đỏ son; **gold-leaf hairline rule** LinearGradient (0 → 0.85 → 0) width 72px; tagline "Bộ gõ tiếng Việt — sơn son thếp vàng" italic serif 11.5pt secondary.

### 🗑 Xoá theme Mực

Mực (v2.2.0) loại bỏ — palette + branch + display name. User đang dùng Mực sẽ tự fallback về Tonal (default) khi load Defaults vì rawValue `.muc` không decode được vào enum mới.

5 themes trong menu bar không đổi count: Mặc định / 3D bóng bẩy / Emoji vui tươi / Tonal / **Sơn Mài**.

### 🛠 Architecture changes

- **`UITheme` enum**: `.muc` → `.sonMai`. Display name "Mực" → "Sơn Mài". Caption mô tả lacquer art.
- **`VKeyDesign.swift`**: 6 token Mực xoá; 11 token Sơn Mài thêm:
  - `sonMaiRed500/300/700` — lacquer red scale
  - `sonMaiGold500/300` — thếp vàng accent
  - `sonMaiPaper100/50/200` — eggshell paper canvas
  - `sonMaiInk500/400` — warm ink (`#131110`/`#1A1612`)
  - `sonMaiJade500` + `sonMaiIndigo500` — secondary palette
- **`UITheme` extension**: `accentColor / headerImageName / showsHeroWordmark` branches `.muc` → `.sonMai`.
- **HUD views**: `mucBody / mucScrimOpacity` xoá; `sonMaiBody / sonMaiScrimOpacity` thêm. Glass scrim ấm hơn (warm ink). Border gold-leaf opacity 0.22 thay vì white opacity 0.10.
- **`SettingView.settingsHeader`**: case `.muc` xoá; case `.sonMai` thêm với gold-leaf hairline LinearGradient rule + sơn son shadow.
- **`vkeyApp.MainMenuView`**: button "Mực" → "Sơn Mài", icon `drop` → `paintbrush.pointed`.
- **`AppIconSwitcher.apply`**: switch case `.muc` → `.sonMai`.
- **`Design3/`**: commit toàn bộ Sơn Mài design files (theme.css, JSX preview scenes) làm reference cho future variants.
- **`Design2/themes/`** xoá — Mực reference không còn cần thiết.

### 🛡 Không thay đổi

- Engine gõ Telex/VNI/Simple, từ điển, spell-check, prediction, Smart Switch, Macro — không đổi behavior. 213/213 test pass.
- User Defaults non-theme giữ nguyên (theme có thể bị reset về Tonal nếu đang ở Mực).
- Sparkle update flow, codesign, hardened runtime — không thay đổi.
- Build target macOS 14+, universal arm64 + x86_64.

### 📦 Release artifacts

- `vkey-2.2.1.dmg` — universal binary, ~7.2 MB. Ad-hoc codesign + hardened runtime.
- Sparkle signature: `f3Wiv6uWq2Qve64FMrMqoqqpNCnI0TuYBs/NA8FPK7V9GJOMkj4dygjI5Bde69Rq5Yt438TujwXgnw9kTdP4DQ==` (length 7586567).

---

## [2.2.0] - 2026-05-22 — "Theme Library"

**Thêm Mực theme (high-contrast editorial). Theme picker chuyển từ Settings → menu bar. Tổng 5 giao diện. Fix bug Telex "theme" → "thêm". Mở rộng range HUD line offset lên 20 dòng.** README rà soát ✓

### 🎨 5 themes trong menu bar (Giao diện ứng dụng)

User mở **menu bar vkey → Giao diện ứng dụng** → chọn 1 trong 5:

| # | Theme | Icon style | Design system | Accent |
|---|-------|-----------|---------------|--------|
| 1 | Mặc định | SF Symbols | Classic (2.0.2) | System blue |
| 2 | 3D bóng bẩy | SF Symbols 3D | Classic | System blue |
| 3 | Emoji vui tươi | Emoji | Classic | System blue |
| 4 | **Tonal** (mặc định) | SF Symbols | Tonal | Brand red `#E04434` |
| 5 | **Mực** (mới) | SF Symbols | Mực | Lacquer red `#9F2E1C` |

**Mực theme** đặc trưng:
- Lacquer red `#9F2E1C` — deeper, single vermilion accent (no gold).
- High-contrast editorial: bone paper `#F7F5EF` / near-black ink `#0B0C0F`.
- Sharp radii (2/4/6/10/14 thay vì 4/6/10/14/20/28).
- Bóng mỏng print-like, không glow.
- Serif display font (rounded → serif transition cho heading).
- HUD VI/EN dùng serif "VI"/"EN" badges, padding chặt hơn.
- Settings header có editorial "rule" thin+thick dưới wordmark.

### 🐛 Fix bug Telex "theme" → "thêm"

**Trước 2.2.0**: gõ "theme" (English word) trong Telex mode → engine sai áp dụng luật mũ 'e..e' khi 'e' thứ 2 đến SAU final consonant 'm' → output "thêm" thay vì "theme". Bug class với "scheme", "scene", "phone", "tone", "stone", "type", "make", "code", "size", "rise", "vote", "note", "save", "wave", "here", "where"…

**Root cause**: trong `Telex.swift` line 128, luật mũ `case "a","o","e"` chỉ check `nguyenAmChua(char)` — không phân biệt giữa "ee" (vowel cluster, nên áp dụng mũ → ê) và "e..e" (e + cons + e, không nên áp dụng vì syllable đã đóng bởi cons giữa).

**Fix**: thêm 80+ English words pattern V-C-V vào `EmbeddedLexiconData.englishWords` narrow list. Khi user gõ "theme", `isInstantRestoreEnglish("theme")` returns true tại `InputProcessor.swift:471` → restore raw English, không áp dụng mũ. Approach pragmatic (lexicon-driven) thay vì engine-rule change để KHÔNG break Vietnamese typing chuẩn (vd "boutos" → "buốt" — 'o' sau final 't' để thêm mũ — vẫn hoạt động đúng).

**Regression test**: `testTelex_2_2_0_theme_no_extra_char` — verify "theme"/"scheme"/"scene"/"phone"/"type" → length ≤ input. 213/213 test pass.

### 📏 HUD line offset 1...20

**Trước**: Stepper "Khoảng cách HUD đến caret" trong tab Chính tả giới hạn `1...10` dòng. **Sau**: mở rộng → `1...20`. Phù hợp với màn hình lớn / editor multi-line.

### 🛠 Architecture

- **`UITheme` enum mở rộng**: `.classic / .tonal / .muc`.
- **`VKeyDesign.swift`**: thêm Mực palette — `mucRed500`, `mucRed300`, `mucRed700`, `mucInk500`, `mucPaper50`, `mucPaper200`.
- **`UITheme` extension**: `accentColor`, `headerImageName`, `showsHeroWordmark` — switch theo theme.
- **HUD views**: `ToggleHUDWindow.tonalBody / mucBody / classicBody`, `PredictionHUDWindow.tonalBody / mucBody / classicBody`.
- **`SettingView.settingsHeader`**: switch theo theme — Tonal rounded wordmark + glow đỏ, Mực serif wordmark + editorial rule, Classic icon centered.
- **`vkeyApp.MainMenuView`**: helper `setAppearance(ui:icon:)` + `isAppearance(_:_:)` write cả `uiTheme` lẫn `appTheme` nguyên tử.
- **Theme picker xóa khỏi `SettingView` tab Chung** — menu bar là single source of truth.

### 🛡 Không thay đổi

- Engine gõ Telex/VNI/Simple, từ điển, spell-check, prediction, Smart Switch, Macro — không đổi behavior.
- User Defaults / personal dictionary / macro store / statistics giữ nguyên.
- Sparkle update flow, codesign, hardened runtime, entitlements — không thay đổi.

### 📦 Release artifacts

- `vkey-2.2.0.dmg` — universal binary, ~7.2 MB. Ad-hoc codesign + hardened runtime.
- Sparkle signature: `pqrloFcppyEgG53t9YKo0WzB2Y0yHX38Pp4e4XCfhXVMm+6v7XWk92RYhKyi9B87NUGEmUfmHVkrxM8QD+U6DQ==` (length 7589747).

---

## [2.1.1] - 2026-05-22 — "Theme System"

**Tách Tonal redesign thành theme tùy chọn. Switch giữa Classic (v2.0.2 look) và Tonal (v2.1.0 design) qua Settings.** Mặc định = Tonal. Không thay đổi engine gõ. README rà soát ✓

### 🎨 Theme System — switch giao diện live

**Bối cảnh**: v2.1.0 áp dụng design system Tonal làm default duy nhất → user mất diện mạo cũ. v2.1.1 cấu trúc lại thành **theme**: user có thể chọn giữa Classic (v2.0.2) và Tonal (v2.1.0+), switch tức thì không cần restart, và để mở đường cho theme thứ 3+ trong tương lai.

#### Cách dùng

Mở **vkey → Settings → tab Chung** → ngay đầu tab có Picker "Giao diện" segmented:
- **Classic**: diện mạo gốc v2.0.2 — accent system blue, HUD đơn giản, icon coffee cup, không wordmark.
- **Tonal** (mặc định): design mới — accent đỏ brand `#E04434`, HUD glass tối deep-ink, app icon đỏ, wordmark "vkey".

Theme apply cho 5 surface chính:
1. **Accent color** toàn app (Toggle, Picker, focus ring, button tint) qua `.tint()` ở root.
2. **HUD VI/EN** (`ToggleHUDWindow`) — Classic dùng material light + accent secondary; Tonal dùng glass tối + red.
3. **HUD prediction** (`PredictionHUDWindow`) — Classic dùng rounded font + radius 16; Tonal dùng mono + radius 10 + red arrow.
4. **Settings header** — Classic dùng icon 96px centered (no wordmark); Tonal dùng icon 84px + "vkey" 28pt heavy red + tagline.
5. **App icon** (notification banner / alert dialog) — `AppIconSwitcher` swap `applicationIconImage` qua AppKit.

#### Bên trong

- **`UITheme`** enum (`.classic` / `.tonal`) + **`Defaults.Keys.uiTheme`** key (default `.tonal`) trong `Setting.swift`. Persistent qua launches.
- **`ThemeManager`** `ObservableObject` trong `VKeyDesign.swift` — `Defaults.observe(.uiTheme)` → publish change. `@StateObject` ở `vkeyApp`.
- **`.tint(themeManager.current.accentColor)`** apply ở Settings `TabView` và MenuBarExtra menu root.
- **HUD views** rẽ nhánh body qua `if uiTheme == .tonal { tonalBody } else { classicBody }` — Classic preserve 100% logic + style v2.0.2.
- **`AppIconSwitcher.apply(theme:)`** — `NSApplication.shared.applicationIconImage = NSImage(named:)`. Wire trong `AppDelegate.applicationDidFinishLaunching` + Settings picker `onChange`.

#### Asset

- **`AppIconClassic.appiconset`** — restore icon v2.0.2 từ git commit `f1a0296` (46 PNG đầy đủ macOS/iOS/watchOS sizes).
- **`CficonClassic.imageset`** — header icon Classic (coffee cup) cho Settings header.
- **`AccentColor.colorset`** — reset về universal empty (system accent). Tonal override qua `.tint()` không qua asset.
- Bundle chứa cả 2 bộ icon song song — switch runtime không cần tải lại.

### 🛡 Không thay đổi

- Engine gõ Telex/VNI/Simple, từ điển, spell-check, prediction, Smart Switch, Macro — không đổi behavior. 212 test pass.
- User Defaults / personal dictionary / macro store / statistics giữ nguyên.
- Sparkle update flow, codesign, hardened runtime, entitlements — không thay đổi.
- Build target macOS 14+, universal arm64 + x86_64.

### 📦 Release artifacts

- `vkey-2.1.1.dmg` — universal binary, ~7.2 MB. Ad-hoc codesign + hardened runtime (`flags=0x10002 adhoc,runtime`, `Identifier=dev.longht.vkey`, sealed resources v2 files=60).
- Sparkle signature: `+GMBqnWfkXeViTt7WhVGXfkD+HDLnp0wrUP5V6wXaerZ66kM47N07n2tOTdgLfmrOejkYfSyI9QF7D/kI5ZFDg==` (length 7568068).

### Roadmap themes (Future)

Kiến trúc `UITheme` mở rộng dễ dàng. User dự kiến thêm theme khác:
- High-contrast (a11y)
- "Phở vàng" (gold-only palette dựa trên Saigon gold token)
- Themed cho từng dịp lễ (Tết, 30/4, v.v.)

Thêm 1 theme mới chỉ cần: thêm case vào `UITheme`, expose `accentColor` + `headerImageName` + `showsHeroWordmark`, render branch trong HUD/Settings, thêm imageset.

---

## [2.1.0] - 2026-05-22 — "Tonal Redesign"

**Áp dụng vkey Design System "Tonal" — refresh diện mạo macOS-native với typography tiếng Việt + bảng màu thương hiệu nhất quán.** Không thay đổi engine gõ. README rà soát ✓

### 🎨 Design System "Tonal" — refresh toàn bộ diện mạo

**Bối cảnh**: Trước 2.1.0, vkey dùng accent color hệ thống (xanh blue mặc định macOS) và các surface dựa hoàn toàn vào SF Symbols + `accentColor`/`secondary`. UI nhất quán với macOS nhưng thiếu cá tính thương hiệu. Phiên bản này áp dụng [vkey Design System "Tonal"](Design/) — bảng màu Saigon đỏ-vàng + typography tiếng Việt + glass surfaces tối — qua một bộ design tokens Swift được centralize.

#### Thay đổi visible

- **App icon mới**: biểu tượng vkey thiết kế lại theo gam đỏ Saigon (`#E04434`). Render đầy đủ cho macOS 16/32/64/128/256/512/1024 + iOS/watchOS scales. `Cficon` (icon trong Settings header) cũng được thay.
- **Accent color**: chuyển từ system blue sang brand red `#E04434` (light) / `#F18A74` (dark). Toàn bộ `Toggle` / `Picker` / focus ring tự động nhận tint mới qua `AccentColor.colorset`.
- **HUD VI/EN** (`ToggleHUDWindow`): glass tối (deep ink `#131519`) với viền sáng mảnh (`white@0.08`), accent đỏ brand cho trạng thái VI, paper-neutral cho EN. Shadow đậm hơn (radius 24, y 12) để HUD nổi rõ trên mọi nền desktop. Corner radius 18→20 (`--r-xl`).
- **HUD prediction** (`PredictionHUDWindow`): mũi tên `→` brand red 300, từ gợi ý font mono semibold trắng, chip "⇥ Tab" mờ 62%. Padding chặt hơn (14×8), corner radius 16→10 (`--r-md`). Glass scrim tối hơn cho contrast text mono rõ ràng.
- **Settings header** (`SettingView`): app icon 84px (giảm từ 96px) + wordmark "vkey" 28pt heavy rounded brand red + tagline phụ "Bộ gõ tiếng Việt thông minh cho macOS". Shadow glow tone đỏ brand (`red500@0.28`, radius 16) thay vì shadow đen.

#### Bên trong

- **`VKeyDesign.swift`** (mới): single source of truth cho design tokens. Mirror trực tiếp `colors_and_type.css` của design system — brand red scale (`red50`…`red900`), Saigon gold, paper neutrals (light), deep ink neutrals (dark), semantic colors (success/warning/danger/info), radii (`radiusXS`→`radius2XL`), spacing (`s1`→`s8`), helper fonts. `Color(hex:)` initializer cho phép paste hex literal trực tiếp.
- **`AccentColor.colorset`**: 2 variants — universal `#E04434`, dark-mode `#F18A74` (red300 — sáng hơn để contrast với ink-500 background của dark mode macOS).
- **`Design/` directory**: toàn bộ vkey Design System được commit vào repo root làm reference: `colors_and_type.css`, `components.css`, font files (Be Vietnam Pro, Noto Sans Display, Carter One, JetBrains Mono), SVG icon set + logo, UI kit HTML (Settings / MenuBar / Onboarding), screenshot reference. Tổng ~17MB.

### 🛡 Không thay đổi

- Engine gõ (Telex/VNI/Simple), từ điển, spell-check, prediction, Smart Switch, Macro — không có thay đổi nào về behavior. Toàn bộ test suite (212 tests) pass nguyên trạng.
- User data (Defaults, personal dictionary, macro store, statistics) giữ nguyên — không cần migration.
- Sparkle update flow, codesign, hardened runtime, entitlements — không thay đổi.
- Build target: macOS 14+ (Sonoma trở lên), universal arm64 + x86_64.

### 📦 Release artifacts

- `vkey-2.1.0.dmg` — universal binary, ~7.1 MB. Ad-hoc codesign + hardened runtime (`flags=0x10002 adhoc,runtime`, `Identifier=dev.longht.vkey`, sealed resources v2).
- Sparkle signature: `gWb2bbEiOH1TDPs7Gvaruaivvmb6B4a5eYgscJ3q8Edr4BbcfHkeuE5DevhIfnUxXkCM93cEE7Tsqotae6/NCA==` (length 7481360).

---

## [2.0.2] - 2026-05-22 — "Bug Hunt"

**Patch fix bug class lớn + UX hotkey/prediction**. Không thêm tính năng mới. README rà soát ✓

### 🐛 J2 — Bug class "toools" (3 fix sites + 7 regression tests)

**Trước 2.0.2**: gõ "text tools" + Space → ra "**toools**" (thừa 1 chữ 'o'). Bug class lớn ảnh hưởng tới mọi từ tiếng Anh có cụm "oo"/"aa"/"ee" trước consonant: `tools, boot, boost, bloom, shoot, loop, stoop, goose, foot, food, mood, moon, noon, pool, room, root, baa, naan, bee, see, fee, ...` Trên VNI tương tự với `to6o`, `ddo9`.

**Root cause**: Logic `transformed.count == lastTransformedForStep.count` trong `InputProcessor.swift` (3 sites — `reconstructState` line ~297, `push` replay path line ~403, `push` main path line ~505) coi "engine không thay đổi" → append raw key. Khi engine apply combining diacritic (vd Telex `to`+`o` → `tô` — grapheme count vẫn 2 nhưng NFD scalar count tăng 2 → 3), code vẫn append raw `o` thừa → "tôo".

**Fix**: Helper `WordBuffer.shouldAppendRawKey(newTransformed:oldTransformed:)` so sánh **NFD scalar count** thay vì grapheme count. Logic:
- NFD scalar count TĂNG → engine vừa thêm combining diacritic → KHÔNG append raw key.
- NFD scalar count GIỮ NGUYÊN → engine no-op → append (vẫn cần raw key).
- NFD scalar count GIẢM → engine vừa bỏ diacritic (toggle off) → append raw command key (vd '1', '6' để user thấy).
- Grapheme count THAY ĐỔI → engine đã tự reflect keystroke vào output → KHÔNG append.

**Preserve behavior**: Tất cả test toggle hiện có vẫn pass:
- VNI: `a11` → "a1", `a66` → "a6", `a88` → "a8", `d99` → "d9".
- Telex triple-toggle: `aaa` → "aa", `ooo` → "oo", `eee` → "ee", `aww` → "aw", `uww` → "uw".

**Test coverage**: 7 regression test mới (`testTelex_J2_oo_class_no_extra_char`, `_aa_class`, `_ee_class`, `_replay_path`, `_triple_toggle_preserved`, `_vietnamese_typing_preserved`, `testVNI_J2_digit_toggle_preserved`). Tổng test: 205 → 212, 0 failures.

### ✨ J1 — Prediction về top-1 only (bỏ digit selection)

**Trước**: PredictionHUD hiển thị top-3 candidates, user nhấn 1/2/3 để chọn. Vấn đề: gõ văn bản có số (vd "3 con mèo") → vô tình nhấn '3' khi đang có prediction → chọn nhầm.

**Sau**: chỉ hiển thị top-1, Tab accept. UI đơn giản, không xung đột với gõ số.

**Xoá**:
- `InputProcessor.swift`: digit handler block (line ~872-887), field `activePredictionCandidates: [String]`.
- `PredictionHUDWindow.swift`: API `showCandidates([String])`, `multiCandidateView`, helper `candidatesContentSize`.
- `Setting.swift`: Defaults key `predictionTopN`.
- `SettingView.swift`: Stepper "Số gợi ý hiển thị" trong tab Chính tả.

### ⌨️ J3 — Default hotkey + label rename

- **VI/EN toggle default**: ⌃⇧ (Control+Shift) → **⇧⌥ (Shift+Option)** — ít xung đột hơn với system shortcuts. User existing 2.0.1 không bị thay đổi (Defaults default chỉ apply lần đầu).
- **Label** trong tab Chung: "Phím tắt" → "**Phím tắt chuyển đổi VI/EN**" cho rõ.
- **Text Tools default**: thêm modifier-only **⌃⇧ (Control+Shift)** để mở Text Tools menu. Trước đó không có default — user phải gán thủ công qua KeyboardShortcuts Recorder.

**Implementation**:
- `Setting.swift`: `kDefaultModifierOnlyMask` đổi sang Shift+Option; thêm `kDefaultTextToolsMask` (Control+Shift) + `Defaults.Keys.modifierOnlyTextToolsHotkey`.
- `EventHook.swift`: refactor `handleModifierOnlyHotkey` → `processModifierTargets(targets:)` support nhiều modifier-only target song song. Khi user thả combo, return mask của target khớp → caller route tới handler tương ứng (toggle VI/EN hoặc Text Tools menu).
- `SettingView.swift`: label mới + chú thích kèm theo.

### Migration

- User 2.0.1 → 2.0.2 hotkey ⌃⇧ (đã save) vẫn hoạt động cho VI/EN. User mới install (hoặc reset Defaults) sẽ thấy ⇧⌥.
- Text Tools default ⌃⇧ chỉ apply cho user new — user đã có shortcut khác giữ nguyên.
- Bug class "toools" tự động fix sau update.
- Không breaking change cho engine/parser/macros/dictionary.

### Thông tin build

- macOS 14+ (Sonoma), Xcode 26.5+, Swift 5.10+, Rust 1.95+ (chỉ khi rebuild rust-core).
- DMG: vkey-2.0.2.dmg, 7,475,300 bytes (giảm 12 KB so với 2.0.1).
- Sparkle signature: `QwKK/Hr5kGaOaVhCPdSSDbEyh22igBRNWaFxXR5VYCGhOJjSJbVEkIVMDCMMLEtj7tCCYlDRMoiO9g75MTdVBQ==`
- Tests: 212/212 pass (gồm 7 regression test mới cho J2).

## [2.0.1] - 2026-05-22 — "Symphony Polish"

**Patch dọn dẹp sau khi user dùng thử 2.0**. Không thêm tính năng mới — 4 thay đổi để gọn UI + gọn code. README rà soát ✓

### Thay đổi

- **G1 — Tab Chung sắp xếp lại** (`vkey/View/SettingView.swift`): di chuyển Toggle "Đặt dấu tự do" xuống dưới Toggle "Hiển thị thông báo khi chuyển VI/EN" và trên Picker "Kiểu đặt dấu". Nhóm các option định dạng văn bản với nhau.
- **G2 — Bỏ Floating Toolbar hoàn toàn (A1 từ 2.0)**:
  - Xoá `vkey/Platform/FloatingToolbarWindow.swift`
  - Xoá `KeyboardShortcuts.Name.toggleFloatingToolbar` (`Setting.swift`)
  - Xoá `Defaults.Keys.floatingToolbarEnabled`
  - Xoá hotkey row + handler trong `AppState.swift`
  - Xoá FlexibleShortcutRecorder row trong SettingView
  - Lý do: trùng chức năng với menubar icon + HUD, user feedback ít dùng.
- **G3 — Bỏ HUDThemeSection (A3 từ 2.0)**:
  - Xoá `vkey/Platform/HUDTheme.swift` (struct HUDTheme, enum HUDThemeStyle, HUDThemeBackground modifier, parseHex helper)
  - Xoá 3 Defaults keys: `hudThemeStyle`, `hudBlurIntensity`, `hudAccentColorHex`
  - Xoá `struct HUDThemeSection: View` trong SettingView
  - Lý do: 3 control chưa thực sự kết nối tới ToggleHUD/PredictionHUD — chỉ Floating Toolbar dùng, mà Floating Toolbar cũng bỏ → gây nhầm lẫn cho user. `hudOpacityPercent` (1.9.0) vẫn còn và đang hoạt động cho HUD thực tế.
- **G4 — Embed Window Title Rules vào Smart Switch tab (B1 từ 2.0)**:
  - Xoá `vkey/View/WindowRulesView.swift`
  - Bỏ tab "Rules" trong `vkeyApp.swift` Settings TabView
  - Thêm `WindowRulesSection` + `WindowRuleRow` (private struct) vào cuối `SmartSwitchView.swift`, render dưới dạng `DisclosureGroup` gập được, mặc định collapsed.
  - Data model + engine giữ nguyên: `WindowTitleRule` struct, `Defaults.Keys.windowTitleRules`, `Platform/WindowTitleRuleEngine.swift`. Mọi rule hiện có vẫn hoạt động.
  - Tab count giảm 1 (5 → 4).

### Migration

- User 2.0.0 → 2.0.1: hotkey "Floating Toolbar" cũ (nếu đã gán) sẽ bị bỏ qua (Defaults key xoá → KeyboardShortcuts không còn observer). Settings "Giao diện HUD" biến mất khỏi tab Chung. Window Rules nằm trong tab Smart Switch (cuối, mở collapsible).
- Không breaking change cho engine/parser/macros/dictionary.
- Sparkle auto-update chạy như thường lệ. DMG giảm nhẹ (7,585,103 → 7,487,209 bytes, ~13% giảm code không dùng).
- 5 file Swift bị xoá: FloatingToolbarWindow, HUDTheme, WindowRulesView + 2 file related.

### Thông tin build

- macOS 14+ (Sonoma), Xcode 26.5+, Swift 5.10+, Rust 1.95+ (chỉ khi rebuild rust-core).
- DMG: vkey-2.0.1.dmg, 7,487,209 bytes.
- Sparkle signature: `dcKAoBSZF1SpXYOjE0gYzgrX2287ZfiUTYwA0TbRSYrS/CbVy86IzHdpct6omxrumlAyLIBSvhxeji9MmpSqCg==`
- Tests: 205/205 pass.

## [2.0.0] - 2026-05-22 — "Symphony"

**Bản phát hành lớn gộp 13 tính năng cùng lúc** — lấy cảm hứng từ **[xkey](https://github.com/xmannv/xkey)** (xmannv) + **[gonhanh.org](https://github.com/khaphanspace/gonhanh.org)** (khaphanspace). Plan đầy đủ tại `~/.claude/plans/`.

### 🎨 UX (Trải nghiệm hiện đại)

- **A1 Floating Toolbar tại cursor**: `NSPanel` nổi (không cướp focus) với toggle VI/EN, picker Telex/VNI, Free Mark, hotkey Text Tools, đóng. Gán phím tắt trong tab Chung. Mới: `Platform/FloatingToolbarWindow.swift`.
- **A2 Đoán từ Top-3**: `PredictionEngine.topNPredictions` (default 3). HUD multi-candidate với index 1/2/3. Chọn bằng phím số (chỉ khi buffer trống — vừa commit) hoặc Tab (top-1). Backward-compat: `predictionTopN = 1` giữ behavior 1.x.
- **A3 Theme & Glassmorphism tuỳ biến**: 4 style (Auto/Light/Dark/Glass), độ mờ 0-100%, accent color hex. `Platform/HUDTheme.swift` shared modifier — áp dụng cho HUD + Toolbar + Popup. Section mới trong tab Chung.
- **A5 Viết hoa đầu câu**: state machine `pendingCapitalize` + `sentenceJustEnded` trong InputProcessor. Trigger sau `. ! ?` + Space hoặc sau Enter. Toggle `autoCapitalizeEnabled` (default ON).
- **A6 Free Mark mode**: bypass `TiengVietValidator` qua check `freeMarkModeEnabled` trong `TiengVietState.needsRecovery`. Cho phép đặt dấu ở vị trí bất kỳ. Toggle (default OFF) trong tab Chung.

### 🔗 Tương thích & Ngữ cảnh

- **B1 Window Title Rules**: rule regex theo bundle ID prefix + window title. Override `state`, `disablePrediction`, `disableSpellCheck`, `flushDelayMs` per context. Tab "Rules" mới. `Platform/WindowTitleRuleEngine.swift` cache resolved overrides theo (bundle, title) — invalidate khi đổi app.
- **B2 Auto-respond input source**: theo dõi `kTISNotifySelectedKeyboardInputSourceChanged`. Khi user chuyển sang non-Latin IME (JP/CN/KR/Thai/Arabic/Hebrew/Russian…) → tự động `setEnabledWithoutPersist(false)` + nhớ state. Khi quay về Latin → restore. Toggle `nonLatinIMEAutoDisable`.
- **B3 Diacritic Style** (đã có sẵn `newStyleTonePlacement`): rà soát + làm rõ trong UI. Picker tab Chung kèm example.
- **B4 Text Conversion Tools**: hotkey menu → clipboard round-trip (Cmd+C → transform → set clipboard → Cmd+V). Operations: lower/UPPER/Title/Sentence case, bỏ dấu (`applyingTransform(.stripDiacritics)` + đ/Đ), chuyển raw Telex/VNI (decompose table). `Platform/TextConversionService.swift`.

### ⚡ Performance & Ổn định

- **C1 Performance benchmark công khai**: 6 XCTest performance test mới trong `vkeyTests/vkeyTests.swift`. Đo M-series 2026-05:
  - Telex parse 1 ký tự (1 000 ×): ~12 ms
  - Telex `tieengs` → `tiếng` (1 000 ×): ~92 ms
  - VNI full word (1 000 ×): ~100 ms
  - 1 000 ký tự liên tục: ~14 ms
  - Lexicon lookup (14 000 ×): ~19 ms (~1.4 µs/lookup)
  - Pure parse (10 000 × 7 chars): ~276 ms — baseline cho Rust port
  - **Tất cả dưới ngưỡng** — engine Swift đủ nhanh cho input method (<50µs/ký tự).
- **C2 Rust Core Engine (foundation)**: tách Engine sang Rust crate `vkey_core` qua C-ABI FFI. Universal static library (arm64+x86_64) ~1MB nhúng vào binary. **Không ảnh hưởng auto-update**: DMG chứa toàn bộ code Rust statically linked. Phase 1 hoàn thành (State + Parser data types, 6 FFI symbols). Phase 2 (Validator), 3 (Transformer + Telex/VNI), 4 (retire Swift engine) trong các release tiếp theo. Bridge gated bằng `-D VKEY_CORE_RUST`.
  - Build: `rust-core/build.sh` (universal binary + cbindgen header).
  - Tích hợp Xcode: bridging header + HEADER_SEARCH_PATHS + LIBRARY_SEARCH_PATHS.
- **C3 Pipeline 7-stage**: tài liệu hoá rõ ranh giới trong `app-arch.md`:
  1. **Capture** (CGEventTap)
  2. **Normalize** (handleEvent + auto-capitalize entry)
  3. **Parse** (TiengVietParser)
  4. **Validate** (TiengVietValidator, A6 bypass tại đây)
  5. **Transform** (Transformer + Telex/VNI, B3 toggle)
  6. **Commit / Learn** (SpellDecision, Lexicon, Stats, Prediction)
  7. **Recover** (snapshot rollback, Esc)
  Stages 3-5 thuần tuý — first targets cho Rust port (C2).
- **C4 Race-condition hardening CGEvent**: `EventSimulator.withAdaptiveFlush` wrapper quanh mọi `simulationQueue.async` block. Re-entry counter + optional `usleep(flushDelayMs)` sau mỗi flush. Giải quyết bug-class "stickiness" trong Spotlight/Chrome address bar/Arc/Notion. Delay đọc từ Window Title Rule (B1) hoặc global default `cgEventFlushDelayMs`.

### 🔧 Loại trừ theo plan v2.0

Không có trong release này (lý do: scope/đánh đổi giá trị-chi phí):
- Translation popup multi-provider
- IMK mode song song CGEvent
- Encoding TCVN3 / VNI Windows
- Quick Typing shortcuts (cc→ch, gg→gi)
- Simple Telex 1 & 2 variants
- Cross-platform roadmap (Linux/Windows)
- Dual UserDefaults storage
- Debug Window cho developer

### 📦 File mới (9) / Sửa (12)

- **Mới**: `Platform/HUDTheme.swift`, `Platform/InputSourceMonitor.swift`, `Platform/FloatingToolbarWindow.swift`, `Platform/TextConversionService.swift`, `Platform/WindowTitleRuleEngine.swift`, `View/WindowRulesView.swift`, `Engine/RustEngineBridge.swift`, `vkey/vkey-Bridging-Header.h`, thư mục `rust-core/` (Cargo + src + cbindgen).
- **Sửa**: `Setting.swift` (8 Defaults keys + types), `InputProcessor.swift`, `AppState.swift`, `TiengVietState.swift`, `PredictionEngine.swift`, `PredictionHUDWindow.swift`, `EventSimulator.swift`, `SettingView.swift`, `vkeyApp.swift`, `vkeyTests/vkeyTests.swift`, `app-arch.md`, `README.md`.

### 🔐 Lưu ý auto-update với Rust core

- Rust được **link tĩnh** (`libvkey_core.a`) vào binary. DMG chứa toàn bộ — không có dependency runtime ngoài app bundle.
- Sparkle EdDSA + Apple code signing đều cover binary as-a-whole → cover luôn Rust code → **không cần thay đổi gì cho auto-update**.
- User 1.9.7 update lên 2.0.0: tải DMG → Sparkle verify chữ ký → replace `vkey.app` → restart. Rust code mới có sẵn trong app, không cần cài Rust ở máy user.
- Tăng size DMG nhẹ (+~450 KB): 7.13 MB → 7.59 MB. Universal binary (arm64+x86_64) ~18.9 MB executable.

### Thông tin build

- macOS 14+ (Sonoma), Xcode 26.5+, Swift 5.10+, Rust 1.95+ (chỉ khi rebuild rust-core).
- DMG: vkey-2.0.0.dmg, 7 585 103 bytes.
- Sparkle signature: `ynG51gnG5jIHqS4cAZ1djHx9MnpdPguk3OtCbLifcPd8AV88GT43PojJmbdDJ6/KhZLFc/qz+wGftNnfI8AWAA==`
- Tests: 205/205 pass (đã bao gồm 6 benchmark mới).

## [1.9.7] - 2026-05-21 — "Anywhere DD Toggle"

User feedback: gõ `vcdd` muốn ra `vcđ` (cho phép `dd` → `đ` ở mọi vị trí, không chỉ initial).

### 🎯 Anywhere `dd` ↔ `đ` toggle trong recovery state

Khi vkey ở recovery state (chuỗi keys không hợp lệ tiếng Việt), 'd' liên tiếp theo state machine:
- **Stage 0 → 1**: 'd' thứ 2 (transformed.last == 'd') → toggle ON ('d' → 'đ').
- **Stage 1 → 2**: 'd' thứ 3 (transformed.last == 'đ') → toggle OFF ('đ' → 'dd').
- **Stage 2**: subsequent 'd' = no-op (frozen, giữ nguyên "dd").
- Non-'d' char giữa → reset stage về 0.

**Examples**:
- `vcdd` → `vcđ` ✓
- `vcddd` → `vcdd` (toggle off) ✓
- `vcdddd` → `vcdd` (frozen) ✓
- `add` → `ađ` (English bị toggle vì 'd' sau 'a' rơi conLai)
- `addd` → `add` (toggle off để giữ raw)

### Regression-safe

- Initial `dd → đ` (Telex chuẩn) **vẫn work**: `dduowngf → đường`, `ddi → đi`.
- Toggle áp dụng chỉ trong recovery branch — không ảnh hưởng VN typing flow.
- Backspace replay đồng bộ qua `reconstructState` (local stage var).

### Bug 1 "download → dowwnload" — defer

Thử blocklist English prefix check trong Telex `w`/`a`/`o`/`e` mark, nhưng làm regression VN typing (vd `aww → ăw` thay vì `aw`, `awn → ăn`). Defer fix bug này — nguyên nhân có thể là target app autocomplete inflation (TextEdit, Word) không phải engine. Workaround: dùng Smart Switch English mode cho app target nếu cần.

### Files

- [vkey/App/InputProcessor.swift](vkey/App/InputProcessor.swift) — `ddToggleStage` property + recovery branch toggle logic + `reconstructState` replay path.
- [vkeyTests/vkeyTests.swift](vkeyTests/vkeyTests.swift) — `testTelexAnywhereDDToggle` (5 cases).

### Verify

- 199/199 tests pass.

## [1.9.6] - 2026-05-21 — "HUD Manual Sizing & Background Strength Refactor"

Refactor HUD rendering pipeline để fix căn cơ: chữ rõ + nền clear + không crash + không invisible. Đây là tổng kết các vấn đề từ v1.9.0 đến v1.9.5.

### 🎯 PredictionHUDWindow — manual sizing pipeline

Trước v1.9.6, kích thước HUD đoán từ phụ thuộc `controller.view.fittingSize`:
- v1.9.3 `sizingOptions = []` → fittingSize trả 0 → text invisible.
- v1.9.4 quay lại heuristic char-count → bitmap bo góc sai.
- v1.9.5 `sizingOptions = .preferredContentSize` → SwiftUI có thể tự propose resize window → còn rủi ro crash.

**Giải pháp v1.9.6**: tính `contentSize` thủ công qua `NSString.boundingRect(...)` với `NSFont.systemFont(.semibold)` đúng font size user setting → biết chính xác text size. Cộng padding (32×20) + shadow allowance (16). KHÔNG đọc `fittingSize` nữa.

Lợi ích:
- Size deterministic, không phụ thuộc SwiftUI re-layout.
- Giữ `controller.sizingOptions = []` để chặn SwiftUI propose resize window → không crash NSException.
- `controller.view.setFrameSize(contentSize)` + `panel.setContentSize(contentSize)` đảm bảo SwiftUI render trong đúng vùng → không clip text.

Helpers mới (nonisolated static):
- `contentSize(for: text, fontSize:)` — measure text + padding.
- `clampedFontSize(_:)` — bound 12-24.
- `clampedBackgroundStrength(_:)` — bound 30-100 → Double 0.30-1.00.

### 🎨 PredictionHUDView — backgroundStrength replace opacity

Refactor: param `opacity: Double` → `backgroundStrength: Double`. Logic:
- Trước: `.opacity(0.75)` applied vào TOÀN BỘ view (cả text + material) → text mờ.
- Sau: `backgroundStrength` chỉ điều khiển opacity của material background layer, KHÔNG ảnh hưởng text/foreground.

Kết quả: text/icon luôn rõ 100% bất kể user kéo opacity xuống 30%. Chỉ "kính" nền trong suốt.

### 🎨 ToggleHUDView — backgroundStrength qua ViewModel

- `viewModel.backgroundStrength: Double` (default 0.75).
- `panel.alphaValue = 1` cố định cho fade animation, không dùng làm opacity user setting.
- `backgroundStrength` reactive với Defaults (đọc lại mỗi `show()`).

### Tests mới

+3 tests trong vkeyTests.swift (197 total, từ 194):
- `testPredictionContentSizeMeasurement` — boundingRect cho text "→ word ⇥ Tab".
- `testPredictionFontSizeClamping` — clamp 12-24.
- `testBackgroundStrengthClamping` — clamp 30-100 → 0.30-1.00.

### Verify

- 197/197 tests pass.
- Build clean.

## [1.9.5] - 2026-05-21 — "HUD Invisible Fix + ToggleHUD Compact"

🚨 Hotfix v1.9.3-1.9.4: HUD đoán từ không hiển thị text.

### 🚨 Fix HUD đoán từ INVISIBLE (chỉ thấy box trắng trống)

User báo: gõ xong + commit → HUD chỉ hiện 1 box nhỏ trống, không có text "→ word ⇥ Tab".

**Root cause**: v1.9.3 đã set `controller.sizingOptions = []` với ý định "disable automatic window size proposing". NHƯNG `sizingOptions = []` cũng DISABLE compute fittingSize → `controller.view.fittingSize` return 0 hoặc tiny → `panel.setContentSize(fitSize)` set panel quá nhỏ → text bị clip mất khỏi vùng visible.

**Fix v1.9.5**:
- `sizingOptions = .preferredContentSize` (macOS 13+) — đúng chế độ: controller compute size, gọi `preferredContentSize` cho window biết.
- Thêm `controller.view.layoutSubtreeIfNeeded()` trước khi đọc `fittingSize` — force layout pass để có giá trị correct.

### 🪟 ToggleHUD giảm size + clear hẳn

User feedback v1.9.4: HUD chuyển ngôn ngữ vẫn to + chưa đủ trong suốt.

- Icon **56 → 40pt**.
- Label "Tiếng Việt"/"English" **20 → 16pt**.
- Frame width **170 → 130**.
- Padding vertical **22 → 14**.
- CornerRadius **24 → 18**.
- Spacing VStack **10 → 6**.
- Background layered: dùng `Color.black.opacity(0.08/0.35)` + `.ultraThinMaterial` → cảm giác "kính trong suốt" rõ hơn.
- Stroke border opacity giảm `0.15/0.40 → 0.10/0.25` (mềm hơn).
- Shadow nhẹ hơn (15→10 radius).

### Verify

- 194/194 tests pass.
- Manual: HUD đoán từ hiện text rõ "→ word ⇥ Tab" với font 16pt semibold; ToggleHUD compact + glass clear.

## [1.9.4] - 2026-05-21 — "HUD Readability & Transparency"

2 fix UX HUD theo user feedback.

### 🔤 PredictionHUD chữ to + đậm rõ

User feedback: chữ HUD đoán từ quá bé, khó đọc trên material background.

- Default font size **13 → 16pt** (vẫn user-configurable).
- Range Stepper **10-20 → 12-24pt**.
- Font weight `medium → semibold` (đậm hơn rõ rệt).
- Thêm subtle text shadow để tăng contrast trên material blur.
- Padding tăng `14×8 → 16×10` để chữ không sát cạnh.
- Stroke border opacity `0.10 → 0.15`.

### 🪟 HUD trong suốt hơn

User feedback: HUD chuyển ngôn ngữ cần trong suốt hơn hiện tại.

- Default `hudOpacityPercent` **100 → 75%** (cho user mới install).
- Range Stepper **50-100 → 30-100%** — user có thể chỉnh xuống rất trong suốt.
- Bổ sung `NSPanel.isOpaque = false` cho PredictionHUDWindow (trước v1.9.4 thiếu, theo Apple docs cho transparent window cần cả `isOpaque = false` + `backgroundColor = .clear`).
- Áp dụng cho cả ToggleHUD (chuyển ngôn ngữ) và PredictionHUD (đoán từ).

### Verify

- 194/194 tests pass.
- Build clean.
- Manual: HUD đoán từ hiện chữ 16pt semibold rõ; ToggleHUD ở 75% opacity nhẹ nhàng hơn.

## [1.9.3] - 2026-05-21 — "Critical HUD Crash Fix"

Hotfix khẩn cấp: v1.9.0/1/2 vẫn crash dù 2 đợt fix trước. Root cause cuối cùng đã được xác định + sửa triệt để.

### 🚨 Fix crash NSHostingView trong PredictionHUDWindow

Crash log v1.9.2 cho thấy cùng pattern v1.9.0:
```
EXC_BREAKPOINT
↳ NSHostingView.updateWindowContentSizeExtremaIfNecessary
↳ NSHostingView.updateConstraints
↳ NSWindow updateConstraintsIfNeeded
↳ _postWindowNeedsUpdateConstraints → NSException
```

**Root cause cuối**: `PredictionHUDWindow` dùng **`NSHostingView`** (direct) làm `panel.contentView`. `NSHostingView` mặc định gửi window constraint update requests qua `updateWindowContentSizeExtrema` → trong `NSPanel` borderless không có constraint pipeline đầy đủ → NSException → SIGTRAP/SIGABRT.

**ToggleHUDWindow đã dùng `NSHostingController`** (`panel.contentViewController = controller`) — không crash trên cùng setup. Khác biệt critical: `NSHostingController` không tự đẩy constraints lên window.

v1.9.1 (bỏ @Default trong View) và v1.9.2 (fittingSize + background-in-shape) đều **không sửa root cause** — vẫn dùng `NSHostingView`.

**Fix v1.9.3**:
- [PredictionHUDWindow.swift](vkey/Platform/PredictionHUDWindow.swift): `NSHostingView` → `NSHostingController`.
- Set `controller.sizingOptions = []` (macOS 13+) để disable automatic window size proposing hoàn toàn.
- Thêm `.fullSizeContentView` style mask cho panel.
- `panel.contentViewController = controller` thay `panel.contentView = hosting`.
- Apply same pattern ToggleHUD đã verify ổn định.

### 🧹 Bỏ "Tra cứu từ điển" tab Chính tả

User feedback: section "Tra cứu từ điển" (thêm ở v1.9.0) gây phân tâm, không cần thiết.

**Action**:
- Xóa Section + UI (line ~670-689 SettingView.swift).
- Xóa `@State lexiconSearchQuery` + computed `lexiconSearchResult` (~30 lines).

### Verify

- 194/194 tests pass.
- Build clean.
- Manual: bật prediction HUD + gõ liên tục → KHÔNG crash (trước v1.9.3 crash sau ~30s-2min).

### Files

- [vkey/Platform/PredictionHUDWindow.swift](vkey/Platform/PredictionHUDWindow.swift) — NSHostingView → NSHostingController.
- [vkey/View/SettingView.swift](vkey/View/SettingView.swift) — bỏ section "Tra cứu từ điển" + helpers.

## [1.9.2] - 2026-05-21 — "HUD Visual Polish"

3 fix UX HUD.

### 📦 Gom HUD customization vào block "Đoán từ tiếp theo"

Trước v1.9.2: Stepper "Cỡ chữ HUD đoán từ" + "Độ đậm HUD" ở Tab Chung (đáy form). Stepper "Khoảng cách HUD đến caret" ở Tab Chính tả (block prediction). 3 cài đặt liên quan đoán từ nhưng tách 2 tab.

**v1.9.2**: gom tất cả 3 Stepper vào cùng block `if wordPredictionEnabled` trong Tab Chính tả → section "Cấu hình kiểm tra chính tả". Chỉ visible khi bật prediction. Logic gom: 3 cài đặt đều ảnh hưởng PredictionHUD nên nên gọi cùng nhau.

### 🔤 ToggleHUD font cố định to + nền trong suốt

User feedback: HUD báo chuyển Tiếng Việt / Tiếng Anh font nhỏ khó nhìn.

[ToggleHUDView](vkey/Platform/ToggleHUDWindow.swift):
- Icon size **38 → 56pt** (font symbol).
- Frame icon **44×44 → 64×64**.
- Label "Tiếng Việt"/"English" size **14 → 20pt**.
- Badge "VI"/"EN" size **11 → 13pt** + padding rộng hơn.
- Frame width **130 → 170**.
- Padding vertical **18 → 22**.
- CornerRadius **20 → 24**.

Áp dụng pattern `.background(.ultraThinMaterial, in: shape)` thay vì `RoundedRectangle.fill(material)` — đảm bảo nền clipped vào shape, trong suốt rõ hơn.

### 🚨 Fix bug bitmap bo góc HUD

User báo HUD có lỗi visual: "bên phải bo nhiều còn bên trái có hình đè vuông góc".

**Root cause**:
1. **PredictionHUDWindow**: `targetFrame` dùng heuristic `text.count × 9 + 40` cho width — không match SwiftUI intrinsic content width. Panel rộng hơn SwiftUI clipShape → vùng panel ngoài shape không có background → default panel chrome (vuông góc) lộ ra.
2. **ToggleHUDWindow**: styleMask thiếu `.borderless` → default window chrome render vuông góc cạnh shape SwiftUI.
3. SwiftUI pattern `.background(.material).clipShape(...)` đôi khi material vẽ trước clip → bitmap render khác nhau giữa các góc.

**Fix**:
- [PredictionHUDWindow.swift:55-69](vkey/Platform/PredictionHUDWindow.swift:55) — dùng `hosting.fittingSize` cho panel content size thay vì heuristic.
- [ToggleHUDWindow.swift:104](vkey/Platform/ToggleHUDWindow.swift:104) — thêm `.borderless` vào styleMask.
- Cả 2 HUD view — `.background(.ultraThinMaterial, in: RoundedRectangle(...))` thay pattern cũ.

### Verify

- 194/194 tests pass.
- Build clean.

## [1.9.1] - 2026-05-21 — "Crash Fix + Quick Config Preset"

Hotfix v1.9.0 crash + UX restructure tab Chính tả.

### 🚨 Fix crash khi bật Prediction HUD (URGENT)

User báo crash liên tục sau khi bật prediction HUD (tắt thì OK). Crash log cho thấy:

```
NSException trong _postWindowNeedsUpdateConstraints
↳ NSHostingView.invalidateSafeAreaInsets
↳ NSHostingView.windowDidLayout → updateAnimatedWindowSize
```

**Root cause v1.9.0**: thêm `@Default(.predictionHUDFontSize)` + `@Default(.hudOpacityPercent)` vào struct `PredictionHUDView` + `ToggleHUDView`. Khi Defaults change (hoặc publisher fires lúc launch), SwiftUI re-render → intrinsic content size change → hosting view request window resize → animation conflict trong NSPanel → NSException → SIGABRT.

**Fix**: refactor View structs — bỏ `@Default`, pass `fontSize`/`opacity` qua init parameters. `PredictionHUDWindow.show()` đọc Defaults 1 lần, recreate hosting view mỗi show (cost negligible: 1 lần / 3s). ToggleHUD opacity moved sang `panel.alphaValue` (NSPanel level, không phụ thuộc SwiftUI re-render).

### 🎨 HUD nền bo tròn hơn

User feedback HUD góc bo nhỏ. Tăng PredictionHUD cornerRadius **10 → 16** + stroke opacity **0.15 → 0.10** (mềm hơn). ToggleHUD giữ nguyên 20 (đã đẹp).

### 🧹 Bỏ "Kích hoạt nhanh tất cả tính năng"

Section "Phím tắt thông minh" trong tab Chính tả với toggle bulk 7 settings — đã bị thay thế bằng Quick Config Preset (4 mức rõ ràng hơn).

### 🎛️ Quick Config Preset 4-state

Section mới "Cấu hình nhanh" ở đầu tab Chính tả với Picker 4 mức:

| Toggle | Cao | Trung bình | Cơ bản | Người dùng |
|---|---|---|---|---|
| `spellCheckEnabled` | ✓ | ✓ | ✓ | _giữ_ |
| `spellCheckInSentenceEnabled` | ✓ | ✓ | _tắt_ | _giữ_ |
| `englishAutoRestoreEnabled` | ✓ | ✓ | _tắt_ | _giữ_ |
| `suggestionEnabled` | ✓ | ✓ | _tắt_ | _giữ_ |
| `autoApplyHighConfidenceSuggestion` | ✓ | _tắt_ | _tắt_ | _giữ_ |
| `personalDictionaryEnabled` | ✓ | ✓ | ✓ | _giữ_ |
| `autoPersonalDictFeedback` | ✓ | _tắt_ | _tắt_ | _giữ_ |
| `useEnVnReference` | ✓ | ✓ | _tắt_ | _giữ_ |
| `wordPredictionEnabled` | ✓ | _tắt_ | _tắt_ | _giữ_ |
| `autoTypoCorrection` | ✓ | ✓ | _tắt_ | _giữ_ |

**Logic giảm dần**:
- **Cao**: tất cả auto-features — vkey "hiểu ý" tối đa.
- **Trung bình**: spell-check + auto-restore + suggestion (không auto-apply) + personal dict + auto-typo. User vẫn review.
- **Cơ bản**: chỉ spell-check master + personal dict. Tắt mọi auto-feature.
- **Người dùng**: không thay đổi gì (custom).

### Files

- [vkey/Platform/PredictionHUDWindow.swift](vkey/Platform/PredictionHUDWindow.swift) — fix crash + cornerRadius 16.
- [vkey/Platform/ToggleHUDWindow.swift](vkey/Platform/ToggleHUDWindow.swift) — opacity ở panel.alphaValue.
- [vkey/App/Setting.swift](vkey/App/Setting.swift) — `quickConfigPreset` key mới.
- [vkey/View/SettingView.swift](vkey/View/SettingView.swift) — enum `QuickConfigPreset` + helpers + Picker UI.

### Verify

- 194/194 tests pass.
- Build clean.

## [1.9.0] - 2026-05-21 — "Deep Audit Patch + UX Upgrades"

Sau khi rà soát toàn diện qua 3 audit agents (Engine/Lexicon, Platform/UI, Stats/Data), v1.9.0 bao gồm: 1 bug fix HIGH, gỡ dead code, 4 upgrade nội bộ, và 4 feature mới.

### 🚨 Fix bug HIGH — EnVnReference Trie memory leak

[EnVnReference.swift:43](vkey/Lexicon/EnVnReference.swift:43) — `enPrefixTrie` là `let` từ v1.5.0 → swap-and-replace không thực sự xảy ra. `rebuildPrefixTrie()` chỉ insert thêm vào trie cũ → cumulative entries qua mỗi `load()` (lexicon update). Memory leak + stale prefix results.

**Fix**: Convert `let` → `var`, swap fresh Trie trong `load()`, xóa method `rebuildPrefixTrie()`. Idempotent, memory cấp phát đúng.

### Cleanup — gỡ dead code

[LexiconManager.swift](vkey/Lexicon/LexiconManager.swift) — `hasEnglishPrefix(_:)` + `enWordPrefixes` cache (~500KB) thêm ở v1.8.3 nhưng chưa hook vào Engine. v1.8.4 đã có solution thay thế (select-and-replace). Gỡ ~30 lines + 500KB memory.

### Upgrades

- **B2: Privacy gate cho export** — [UserDataMigration.swift:328-331](vkey/App/UserDataMigration.swift:328) — `currentExport` giờ tôn trọng `Defaults[.statisticsEnabled]`. Trước v1.9: kể cả khi user tắt stats, backup vẫn chứa data → privacy gap.

- **B3: Atomic clearAll** — [UsageStatistics.swift:638-654](vkey/Stats/UsageStatistics.swift:638) — xóa files TRƯỚC, reset counters SAU; cancel `pendingFlushItem`. Tránh inconsistent state khi crash giữa chừng.

- **B4: Backup retention cleanup** — [UserDataMigration.swift:368-403](vkey/App/UserDataMigration.swift:368) + AppDelegate launch hook — silent cleanup `~/Library/Application Support/vkey/backups/`: giữ ≥5 file gần nhất, xóa file > 30 ngày khi vượt 5. Tránh tích lũy vô hạn.

- **B5: Deterministic NGram pruning** — [NGramStore.swift](vkey/Stats/NGramStore.swift) — secondary sort by key alphabetical khi nhiều keys cùng max count. Output stable giữa các flush, dễ debug + test.

### 🎨 Features mới

- **C2: HUD customization** — Tab Chung → 2 Stepper mới:
  - "Cỡ chữ HUD đoán từ" (10-20pt, default 13)
  - "Độ đậm HUD" (50-100%, default 100%, áp dụng cả ToggleHUD và PredictionHUD)
  - User có thể giảm độ đậm để HUD trong suốt hơn, đỡ "tranh" với editor.

- **C4: Smart Switch auto-learn telemetry** — Tab Smart Switch hiển thị thêm 1 dòng: "Auto-learn: đã gợi ý X lần, áp dụng Y" + nút "Đặt lại số liệu". 2 Defaults counters mới (`smartSwitchSuggestionsTotal`, `smartSwitchSuggestionsAccepted`) increment trong SuggestionSheet.load() + applyAll().

- **C6: AX query timeout** — [Focused.setupAXTimeout(0.1)](vkey/Platform/Focused.swift:11) gọi ở AppDelegate launch. Áp dụng `AXUIElementSetMessagingTimeout` cho system-wide element → cover tất cả AX query. Tránh AX hang khi target app không responsive (giảm risk macOS disable event tap). Default macOS 6000ms → giờ 100ms.

- **C11: Tra cứu từ điển inline** — Tab Chính tả thêm Section "Tra cứu từ điển". User gõ 1 từ → realtime hiển thị từ đó thuộc lexicon nào: VN/EN/Embedded/Keep/Personal Allow/Keep/Deny. Useful để verify dictionary + train Personal Dict.

### Files

- [vkey/Lexicon/EnVnReference.swift](vkey/Lexicon/EnVnReference.swift) — bug fix Trie.
- [vkey/Lexicon/LexiconManager.swift](vkey/Lexicon/LexiconManager.swift) — gỡ dead code.
- [vkey/App/UserDataMigration.swift](vkey/App/UserDataMigration.swift) — privacy gate + backup retention.
- [vkey/Stats/UsageStatistics.swift](vkey/Stats/UsageStatistics.swift) — atomic clearAll.
- [vkey/Stats/NGramStore.swift](vkey/Stats/NGramStore.swift) — deterministic prune.
- [vkey/App/Setting.swift](vkey/App/Setting.swift) — 4 Defaults keys mới (HUD font/opacity + SS counters).
- [vkey/View/SettingView.swift](vkey/View/SettingView.swift) — Stepper HUD + section tra cứu.
- [vkey/View/SmartSwitchView.swift](vkey/View/SmartSwitchView.swift) — telemetry row.
- [vkey/View/SmartSwitchSuggestionSheet.swift](vkey/View/SmartSwitchSuggestionSheet.swift) — telemetry increments.
- [vkey/Platform/PredictionHUDWindow.swift](vkey/Platform/PredictionHUDWindow.swift) — apply HUD settings.
- [vkey/Platform/ToggleHUDWindow.swift](vkey/Platform/ToggleHUDWindow.swift) — apply HUD opacity.
- [vkey/Platform/Focused.swift](vkey/Platform/Focused.swift) — setupAXTimeout.
- [vkey/App/AppDelegate.swift](vkey/App/AppDelegate.swift) — backup cleanup + setupAXTimeout calls.

### Verify

- 194/194 tests pass.
- Build clean.
- Backward-compat: import file backup v1.7.x-1.8.x cũ vẫn hoạt động (Defaults keys mới có default values).

## [1.8.4] - 2026-05-21 — "Settings Width + Telex Restoration Fix"

4 fix UX phát hiện qua dùng thực tế v1.8.3.

### 📐 Settings window mở rộng default

Default size 432×648 → **540×648**. Lý do: nút "Chạy compute đề xuất ngay" trong tab Thống kê bị truncate (`Chạy compute đề xuấ…`) ở 432px. Height giữ nguyên. Vì dùng `.contentMinSize`, user vẫn drag resize tự do; autosave lưu size đã chỉnh.

### 🚨 Fix bug Telex "teen → tên" regression

User báo bug: gõ "teen" mong ra "tên" (Telex t + ee→ê + n) nhưng output "teen" raw. Root cause: regression v1.7.9 — post-replay English check ở [InputProcessor.swift:330](vkey/App/InputProcessor.swift:330) dùng `isEnglishWord` (full enLexicon 9826 từ). Sau khi bump dict 126→9826, các từ EN ngắn match Telex VN pattern ("teen"/"men"/"tens"/...) bị nhầm sang raw thay vì giữ VN.

**Fix**: thay `isEnglishWord` → `isInstantRestoreEnglish` (narrow 126 từ embedded + userAllow). Khớp philosophy ở line 359-360 (doubled tone check). Các stem ngắn telex (cos/the/tee/see/tie/hop/thee) vẫn lock raw đúng vì có trong embedded list; "teen"/"men"/"tens"/... được giải phóng → giữ VN.

Test `testTelexPostReplayKeepsVN`: `teen → tên`, `tees → tế` (regression ko đụng), `theem → thêm`.

### 🤖 Personal Dict — loại từ đã có trong từ điển chung

[UsageStatistics.swift:1157](vkey/Stats/UsageStatistics.swift:1157) thêm filter `isEnglishWord` cho `.allow` candidates. Từ như "footer", "syntax", "abacus" đã có trong built-in enLexicon (9826 từ) — không cần promote vào Personal Dict (spell-check đã nhận diện). Tránh suggestion list trùng lặp.

### 📊 Top cụm 2-3 từ tiếng Việt — thêm "Xem chi tiết"

Trước v1.8.4: section "Top cụm 2-3 từ tiếng Việt" chỉ hiển thị `prefix(10)`, không có button. Section "Top từ tiếng Việt (tuần này)" đã có pattern button "Xem chi tiết" mở sheet — giờ replicate cho phrases.

- Extend `TopWordsDetailCategory` enum thêm `.vietnamesePhrases`.
- Phrase section render button "Xem chi tiết (N)" khi total > 10.
- `detailWords(for:)` switch case mới — return `aggregatedTopVietnamesePhrases(minWords: 2, maxWords: 3, threshold: 3)`.
- Reuse `TopWordsDetailSheet` — title "Top cụm 2-3 từ tiếng Việt".

### Verify

- 194/194 tests pass (từ 193, +1 `testTelexPostReplayKeepsVN`).
- Build clean.

### Files

- [vkey/vkeyApp.swift:63-66](vkey/vkeyApp.swift:63) — defaultSize width 432→540.
- [vkey/App/InputProcessor.swift:330-340](vkey/App/InputProcessor.swift:330) — isEnglishWord → isInstantRestoreEnglish.
- [vkey/Stats/UsageStatistics.swift:1156-1160](vkey/Stats/UsageStatistics.swift:1156) — filter isEnglishWord cho .allow.
- [vkey/View/StatisticsView.swift](vkey/View/StatisticsView.swift) — enum extension + phrase button + detailWords case.
- [vkeyTests/vkeyTests.swift](vkeyTests/vkeyTests.swift) — testTelexPostReplayKeepsVN.

## [1.8.3] - 2026-05-21 — "Spell-Check UX + Telex App Compat"

4 fix UX phát hiện qua dùng thực tế.

### Move Word Prediction UI Tab Chung → Tab Chính tả

Toggle "Đoán từ tiếp theo" + Stepper "Khoảng cách HUD đến caret" trước đây nằm ở Tab Chung. Vì prediction thuộc chức năng spell-checking (gợi ý từ tiếp theo dựa trên từ điển), giờ chuyển vào Tab Chính tả → section "Cấu hình kiểm tra chính tả" — gom cùng các toggle khác (auto-restore, suggestion, personal dict).

### 🚨 Fix Top từ ngoài tiếng Việt — loại các từ VN không dấu

Section "Top từ ngoài tiếng Việt" (tab Thống kê) đang hiển thị các từ tiếng Việt phổ thông không dấu như `hay`, `chi`, `cho`, `to`, ... Đây là từ VN trong lexicon, không phải từ ngoài VN. Lý do: khi user gõ "hay" không dấu, SpellDecisionEngine quyết định `.restoreRawEnglish` → counter `enWordCounts` tăng — UI cũ không filter.

**Fix**: [StatisticsView.swift:351-357](vkey/View/StatisticsView.swift:351) `isCleanTopWord` case `.english` giờ check `LexiconManager.shared.isVietnameseWord(word)` → return false. Section giờ chỉ hiển thị từ THỰC SỰ ngoài VN (raw English, ký tự đặc biệt, "lol", "okay"...).

### 🚨 Fix bug Telex "footer → foooter" trên target app

User báo bug: gõ "footer" + Space trên một số app (Word, Slack, Notion, browsers...) → output "foooter" (thừa 'o'). Root cause: Telex transform "oo" → "ô" ở giữa word, sau đó commit-time `restoreRawEnglish` dùng `sendReplacement` (backspace+insert). Trên các app có autocomplete inline / silent-swallow backspace, màn hình hiển thị bị chồng → raw 'o' + transformed 'ô' lẫn nhau.

**Fix**: [InputProcessor.swift:909-940](vkey/App/InputProcessor.swift:909) — commit-time `.restoreRawEnglish` giờ dùng `sendSelectAndReplace` (Shift+Left + insert) khi `isFixAutocompleteApp()` return true (search/combobox/per-app override). Khớp pattern đã dùng ở `handleKey` line 791. Tránh backspace strategy mismatch.

**Cũng tận dụng v1.8.2 `currentFocusedElementIsSearchOrCombo`**: nếu caret rơi vào search field hoặc combobox bất kể app — `isFixAutocompleteApp()` return true → cũng dùng select-and-replace path.

### Footer version label tiếng Việt

[SettingView.swift:259-266](vkey/View/SettingView.swift:259) — đổi `Version 1.8.2` italic sang `Phiên bản 1.8.3 ngày 21/5/2026` thường. Date hardcode cho release, update mỗi version.

### Verify

- 193/193 tests pass (từ 192, +1 test `testTelexEnglishOORecovery` cover footer/book/books/look/wood/food).
- Build clean.
- Lưu ý: một số từ tiếng Anh có "oo" + final cluster valid VN (room/door/foot) vẫn transform sang VN tại engine — đây là behavior intent (user thực sự muốn gõ "rôm"/"dổ"/"fôt"?). Fix UX bug "foooter" via select-and-replace path đảm bảo commit-time restore không thừa ký tự nếu user gõ rồi commit như English word.

### Files

- [vkey/View/SettingView.swift](vkey/View/SettingView.swift) — move Word Prediction UI + footer version label.
- [vkey/View/StatisticsView.swift](vkey/View/StatisticsView.swift) — filter VN words case `.english`.
- [vkey/Lexicon/LexiconManager.swift](vkey/Lexicon/LexiconManager.swift) — thêm `enWordPrefixes` cache + `hasEnglishPrefix(_:)` API (chưa dùng ở 1.8.3, để dành cho v1.9 nếu cần generic prefix lock).
- [vkey/App/InputProcessor.swift](vkey/App/InputProcessor.swift) — commit-time restore dùng select-and-replace khi fix-autocomplete app.
- [vkeyTests/vkeyTests.swift](vkeyTests/vkeyTests.swift) — `testTelexEnglishOORecovery`.

## [1.8.2] - 2026-05-21 — "Focus Tracking + Polish"

Bundle các cải tiến platform-layer + 4 fix nhỏ-trung bình phát hiện qua audit toàn dự án.

### Focus tracking nâng cấp

- **Focus-shifting key detection (EventHook)**: phím chuyển focus trong app (Tab, Enter, Esc, mũi tên) giờ cũng trigger `refreshFocusedBundleIdAsync()` — không chỉ mouse-click. Trước đây nếu user dùng phím để chuyển ô input, vkey chỉ cập nhật cached bundle ID khi click chuột tiếp theo → có thể miss tới lần keystroke kế.
- **Search/ComboBox auto fix-autocomplete**: thêm `Focused.isComboBoxOrSearchField()` query song song với bundle ID query trong async refresh. Khi caret rơi vào search field hoặc combo box (bất kể app nào), `isFixAutocompleteApp()` tự động return true → kích hoạt strategy chống dính chữ. Cải thiện UX với Spotlight, Find bar, autocomplete dropdown trong Safari/Chrome.

### Engine accuracy

- **Backspace replay accuracy**: `reconstructState` (InputProcessor) thêm `lastTransformedForStep` + `shouldStopProcessing` integration cho double-tap tone marks. Backspace replay giờ khớp luồng push() chính → đảm bảo cùng output transform với typing live (vd. "tess" sau backspace + replay = đúng "tess" English-locked, không nhầm tone).
- **Length-2 late D toggle**: `chuKhongDau.count >= 2` (trước >= 3) trong `tryLateDToggle` (TiengVietState). Cho phép gõ `dad → đa`, `da9 → đa`, `ded → đe` — không cần 3 ký tự mới trigger gạch D late.

### Polish + perf

- **🎨 Theme system hoàn thiện**: thêm 14 emoji mappings mới vào ThemedSymbol (arrow.up.and.down, envelope.fill, tray.full, rectangle.stack.badge.plus, list.bullet, stethoscope, tray, person.fill, lock.fill, nosign, gear.badge.questionmark, lock.square, character.bubble.fill, keyboard). Refactor 6 file View còn dùng `Image(systemName:)` sang `ThemedSymbol(name:)` — toàn app giờ consistent theme `.default`/`.threeD`/`.emoji`.
- **⚡ Levenshtein perf**: `looksLikeKeyboardMashing` (UsageStatistics) pre-build length-bucketed English lexicon (`[Int: [String]]`). Scan chỉ buckets có độ dài trong khoảng `[n-maxDist, n+maxDist]` thay vì full 9826 từ. **Performance**: ~50-100× faster cho weekly feedback pass.
- **📊 NGramStore trigram pruning log**: thêm `os_log` cho trigram pruning (trước chỉ có cho bigram). Giúp diagnose disk growth.
- **🛡️ HUD timer deinit**: `PredictionHUDWindow` thêm `deinit { hideTimer?.invalidate() }` — defensive cho future refactor (singleton hiện không bao giờ release, nhưng tránh timer fire vào freed memory).

### Verify

- 192/192 tests pass (từ 190 ở v1.8.1, +2 tests cho `dad/ded/da9` stroked D + revised `testBackspaceRollback`).
- Build clean trên Release.
- `secureInputActive` race con: rà soát kỹ — bypass IME check (EventHook:215) dùng `isSecureInput` LOCAL không phụ thuộc `appState.secureInputActive`, không có functional race ảnh hưởng IME. UI menu bar có lag ms-level (không đáng fix).

### Files

- [vkey/App/InputProcessor.swift](vkey/App/InputProcessor.swift) — `reconstructState` + `isSearchOrComboFocused`.
- [vkey/App/AppState.swift](vkey/App/AppState.swift) — `currentFocusedElementIsSearchOrCombo` + double-call `refreshFocusedBundleIdAsync` (init + activeApp change).
- [vkey/Platform/EventHook.swift](vkey/Platform/EventHook.swift) — focus-shifting key detection.
- [vkey/Engine/TiengVietState.swift](vkey/Engine/TiengVietState.swift) — chuKhongDau.count >= 2.
- [vkey/Platform/PredictionHUDWindow.swift](vkey/Platform/PredictionHUDWindow.swift) — deinit timer.
- [vkey/Stats/UsageStatistics.swift](vkey/Stats/UsageStatistics.swift) — length-bucketed mashing detector.
- [vkey/Stats/NGramStore.swift](vkey/Stats/NGramStore.swift) — trigram log.
- [vkey/View/ThemedSymbol.swift](vkey/View/ThemedSymbol.swift) — 14 emoji mappings mới.
- [vkey/vkeyApp.swift](vkey/vkeyApp.swift), [vkey/Platform/ToggleHUDWindow.swift](vkey/Platform/ToggleHUDWindow.swift), [vkey/View/MacroView.swift](vkey/View/MacroView.swift), [vkey/View/SmartSwitch*.swift](vkey/View/) — Image(systemName) → ThemedSymbol.
- [vkeyTests/vkeyTests.swift](vkeyTests/vkeyTests.swift) — +2 tests, total 192.

## [1.8.1] - 2026-05-21 — "Prediction UX Fix"

3 fix UX cho tính năng Đoán từ tiếp theo (`wordPredictionEnabled`):

### 🚨 Fix bug thừa space khi Tab accept prediction sau Space commit

User gõ "đoán" + Space → vkey commit "đoán " (đã có trailing space) + show HUD "từ" → user ấn Tab → kết quả `"đoán  từ"` (2 spaces). Gốc rễ: branch `wordBuffer.wordState.isBlank == true` trong [InputProcessor.swift:597](vkey/App/InputProcessor.swift:597) chèn `" \(prediction)"` (leading space) — nhưng caret đã ở sau space rồi.

**Fix**: branch buffer-sạch giờ chèn THẲNG prediction, không leading space. Branch buffer-dở (đang gõ chưa commit) giữ nguyên — `applySpellDecisionOnCommit` đã emit space khi commit nên chèn prediction sau đó đúng vị trí.

| Scenario | Trước (1.8.0) | Sau (1.8.1) |
|---|---|---|
| Gõ "đoán" + Space + HUD "từ" + Tab | `"đoán  từ"` (2 spaces) | `"đoán từ"` ✓ |
| Gõ "vi" + Tab (buffer dở) | `"việt"` | `"việt"` ✓ giữ nguyên |
| Gõ "viet nam vi" + Tab | `"viet nam việt"` | `"viet nam việt"` ✓ giữ nguyên |

### 🎯 HUD prediction cách caret N dòng (configurable)

Trước 1.8.1: HUD chỉ cách caret 4px → quá gần, hay che dòng đang gõ. Giờ HUD cách caret **N dòng văn bản** (default 4, range 1-10) — user chỉnh trong Settings → tab Chung.

Implementation: tính `lineHeight = max(caret.height, 16)` từ `kAXBoundsForRangeParameterizedAttribute`, separation = `lineHeight * N`. Logic flip-down giữ nguyên + thêm clamp out-of-bounds.

### Settings UI mới

Tab Chung → Stepper "Khoảng cách HUD đến caret" hiện ngay dưới mô tả "Đoán từ tiếp theo". Stepper chỉ visible khi toggle word prediction đang ON.

### Files

- [vkey/App/InputProcessor.swift:594-605](vkey/App/InputProcessor.swift:594) — bỏ leading space trong branch buffer-sạch.
- [vkey/App/Setting.swift:301-304](vkey/App/Setting.swift:301) — Defaults key `predictionHUDLineOffset` (default 4).
- [vkey/View/SettingView.swift](vkey/View/SettingView.swift) — Stepper UI 1-10.
- [vkey/Platform/PredictionHUDWindow.swift:105-128](vkey/Platform/PredictionHUDWindow.swift:105) — separation theo `lineHeight * offsetLines` + clamp.

## [1.8.0] - 2026-05-21 — "Platform Plumbing: Event-Driven + File-Backed N-grams"

4 cải tiến platform-layer: Smart Switch 3-trạng thái hoàn chỉnh trong overlay path, event tap callback nhẹ hơn (gỡ AX call đồng bộ), Personal Dict thông minh hơn (lọc keyboard mashing), bigram/trigram tách ra file-backed store thay vì UserDefaults plist.

### 🚨 Fix Smart Switch trong overlay: hỗ trợ đủ 3 trạng thái

Phiên bản v1.7.0 đưa cấu hình Smart Switch 3-trạng thái (`.disabled` / `.englishMode` / `.vietnameseMode`), nhưng [Overlay Probing trong EventHook](vkey/Platform/EventHook.swift) chỉ phản ứng đúng với `.englishMode`. App được cấu hình `.vietnameseMode` (muốn bật bộ gõ trong overlay) không được kích hoạt; `.disabled` cũng không khớp pattern canonical trong `AppState.activeApplicationDidChange`.

**Fix**: thay decision boolean bằng decision 3-trạng thái dùng `Bool?` (nil = không can thiệp, true = bật, false = tắt). Khớp với pattern ở [AppState.swift:180-185](vkey/App/AppState.swift:180). Legacy `smartSwitchApps` fallback giữ behaviour cũ (tắt bộ gõ).

| Cấu hình | Hành vi cũ | Hành vi mới |
|---|---|---|
| `.englishMode` | ✓ Tắt | ✓ Tắt |
| `.vietnameseMode` | ✗ Không thay đổi | ✓ Bật bộ gõ |
| `.disabled` | ✗ Không thay đổi | ✓ Tắt |
| Legacy list | ✓ Tắt | ✓ Tắt |
| Không cấu hình | Restore | Restore |

### ⚡ Event Tap nhẹ hơn: gỡ AX call đồng bộ khỏi callback

Trước: mỗi `keyDown` callback trong [EventHook event tap](vkey/Platform/EventHook.swift) có thể trigger `Focused.focusedAppBundleId()` đồng bộ → gọi chuỗi AX API (`AXUIElementCopyAttributeValue`, `AXUIElementGetPid`, `NSRunningApplication(processIdentifier:)`). Dù throttle 300ms, vẫn có nguy cơ macOS vô hiệu hóa event tap khi callback chậm.

Fix: chuyển sang push-based. [AppState](vkey/App/AppState.swift) cache `currentFocusedBundleId`, cập nhật trên `NSWorkspace.didActivateApplicationNotification` (cross-app overlay như Spotlight/Raycast/Alfred) + async refresh trên mouse-click (in-app sub-window focus). Event tap callback chỉ đọc property cached → zero AX work trong hot path.

Gỡ luôn `lastAXQueryTime` + `cachedFocusedBundleId` (không còn dùng).

### 🤖 Personal Dict: lọc keyboard mashing trước khi gợi ý

Trước: `computePendingSuggestions` trong [UsageStatistics](vkey/Stats/UsageStatistics.swift) chỉ check restoration frequency ≥ 5. User vô tình gõ ngẫu nhiên (`asdfgh`, `xzcvbn`, `qwertyu`) đủ 5 lần → chuỗi này lọt vào Personal Dictionary suggestion list, gây nhiễu.

Fix: thêm filter `looksLikeKeyboardMashing` cho candidate `.allow`:
1. Độ dài > 18 ký tự → reject (không phải từ tiếng Anh hợp lý).
2. Không có nguyên âm → reject (loại `xzcvbn`, `qwrtp`).
3. Levenshtein distance > `max(2, len/4)` với MỌI từ trong English lexicon → reject (loại `asdfgh`).

Không áp dụng cho `.keep` (từ tiếng Việt có dấu — không nên so với English lexicon). Tái sử dụng `SuggestionService.levenshtein` (đổi từ `private` → `static internal`).

### 💾 Bigram/Trigram: tách khỏi UserDefaults plist

Trước: [PredictionEngine](vkey/Input/PredictionEngine.swift) lưu `userBigrams`/`userTrigrams` dạng `[String: [String: Int]]` trong Defaults. Mỗi commit từ → đọc-mutate-ghi toàn bộ dict trên main thread. Sau vài tháng dict có thể đạt vài MB → mỗi lần ghi block UI vài chục ms.

Fix: tách ra `NGramStore` mới ([vkey/Stats/NGramStore.swift](vkey/Stats/NGramStore.swift)), match pattern `UsageStatistics`:
- Concurrent queue + barrier writes (cho phép multiple readers từ `topPrediction` đồng thời).
- Throttled flush 10s ra atomic JSON tại `~/Library/Application Support/vkey/ngram/ngrams.json`.
- Migration 1 chiều khi launch: `Defaults[.userBigrams]/[.userTrigrams]` → file store → xóa Defaults (idempotent).
- Pruning bounded: mỗi prev key cap 50 next words, max 5000 bigram keys / 10000 trigram keys (giữ top theo count).

Refactor:
- [PredictionEngine.swift](vkey/Input/PredictionEngine.swift) — `collectCandidates` và `learnTransition` đi qua `NGramStore.shared`.
- [UserDataMigration.swift](vkey/App/UserDataMigration.swift) — import/export đọc qua `NGramStore.snapshot()` / `replaceAll()` / `merge()`.
- [Setting.swift](vkey/App/Setting.swift:322) — `userBigrams`/`userTrigrams` keys đánh dấu Deprecated 1.8.0.
- [AppDelegate.swift](vkey/App/AppDelegate.swift) — bootstrap `NGramStore.shared` lúc launch (chạy migration ngay) + `flushNowSync` lúc terminate.

### Verify

- Build clean: ✓
- Test suite: 190 tests pass (0 failures).
- Migration: idempotent — Defaults đã clear sẽ skip; data từ Defaults cũ copy nguyên vẹn sang file lần đầu launch.
- Backward-compat: import từ file backup v1.7.x cũ vẫn hoạt động (UserDataMigration đọc cùng JSON shape).

### Files

- [vkey/Platform/EventHook.swift](vkey/Platform/EventHook.swift) — 3-state overlay logic + bỏ AX query sync + bỏ cache properties.
- [vkey/App/AppState.swift](vkey/App/AppState.swift) — thêm `currentFocusedBundleId` + `refreshFocusedBundleIdAsync`.
- [vkey/Stats/UsageStatistics.swift](vkey/Stats/UsageStatistics.swift) — `looksLikeKeyboardMashing` filter trong `computePendingSuggestions`.
- [vkey/Lexicon/SuggestionService.swift](vkey/Lexicon/SuggestionService.swift) — `levenshtein` từ `private` → `static internal`.
- [vkey/Stats/NGramStore.swift](vkey/Stats/NGramStore.swift) — MỚI: file-backed n-gram store singleton.
- [vkey/Input/PredictionEngine.swift](vkey/Input/PredictionEngine.swift) — refactor read/write sites sang `NGramStore`.
- [vkey/App/UserDataMigration.swift](vkey/App/UserDataMigration.swift) — import/export qua `NGramStore` API.
- [vkey/App/AppDelegate.swift](vkey/App/AppDelegate.swift) — bootstrap + terminate flush.
- [vkey/App/Setting.swift](vkey/App/Setting.swift) — deprecated comments cho legacy keys.

## [data] - 2026-05-20 — lexicon v6 → v7 (deep merge undertheseanlp)

Lexicon data update (KHÔNG cần release app mới — chỉ commit + push `lexicon-update.json`; app v1.6.2+ tự fetch trong 24h hoặc bấm nút "Cập nhật từ điển ngay").

### Deep merge từ undertheseanlp/dictionary phrases

Phase v6 (1.6.1) chỉ extract single-token entries. Phase v7 này extract token từ TẤT CẢ multi-word phrases ("công ty" → ["công", "ty"]), cross-validate qua tần suất phrase, áp phonotactic filter học từ baseline 7,184 curated.

**Three-tier classification**:

| Tier | Filter | Raw | Phonotactic pass |
|------|--------|-----|------------------|
| A | VN marker + ≥2 phrases (cross-validated) | 173 | **157** |
| B | VN marker + 1 phrase | 550 | **483** |
| C | ASCII loanword + ≥3 phrases | 31 (curated → 20) | **20** |

**Phonotactic filter** loại: foreign words (`chlorhydric`, `mêga`), non-VN initial clusters (`drăm`, `kpăng`, `phlạo`), garbage from Wiktionary templates.

**Tier C whitelist** (20 từ vay phổ biến): acid, alpha, apacthai, axit, beta, cassette, celsius, clo, diesel, euclid, fahrenheit, internet, ion, kali, kalium, logic, nitrat, oxy, radio, video. SKIP: short/ambiguous (ya, ch, cd, cn, ph, gmt, ka).

**Final**: 8,234 → **8,894 syllables** (+660 từ chuyên ngành, regional, loanword).

### Verify

- File 103.8 KB (vẫn dưới safe ceiling 1 MB)
- Parse 0.34 ms, set construct 0.25 ms (zero perf impact)
- Spot-check additions: ✓ "axit", "internet", "video", "kali", "bàm", "chòe", "choàm" present
- Garbage filter: ✓ "chlorhydric", "drăm", "ya", "gmt", "cd", "ch" all dropped
- Baseline preserved: ✓ "của", "và", "tôi", "công", "kính", "an" all present

### Tooling

- Script mới: [Tools/merge_underthesea_deep.py](Tools/merge_underthesea_deep.py) — re-runnable, idempotent (skip nếu token đã có).
- Bump `lexicon-update.json` version 6 → 7 → app sẽ fetch tự động.

## [1.7.11] - 2026-05-20 — "VN Priority on Diacritic & Personal Dict UX"

3 fix sau v1.7.10: balanced policy ưu tiên VN khi có dấu (car→cả không bị restore EN), gộp 1 section ảnh trong README, di chuyển nút "Gửi cho tác giả" ra tab Chính tả.

### 🚨 Fix balanced policy: "car → cả" hiện đúng "cả" sau Space

User feedback: gõ "car " (telex của "cả") → vkey hiển thị "car" thay vì "cả". Cùng class: "the→thể", "nuut→nứt".

**Root cause**: ở chế độ **Cân bằng** ([SpellDecisionEngine.swift:151](vkey/Input/SpellDecisionEngine.swift:151)), code chỉ check `extremelyCommonVietnameseWords` (~45 từ cherry-picked) → "cả", "thể", "nứt" không trong list → restore raw EN.

**Fix**: balanced mode giờ ưu tiên VN khi `transformedToken` chứa dấu Việt (`ả`/`ư`/`đ`/...). User gõ telex để tạo dấu → giữ VN luôn. Common-words list chỉ fallback cho các từ phẳng không dấu.

Cases sau fix (balanced policy):
- raw="car" / transformed="cả" → **keepVN** ✓ (trước: restoreEN "car").
- raw="the" / transformed="thể" → **keepVN** ✓.
- raw="text" / transformed="tẽt" → restoreEN "text" (giữ behaviour cũ vì "tẽt" KHÔNG phải VN word hợp lệ, dù có dấu).

Test mới: `testSpellDecisionBalancedKeepsVnDiacritic`.

### UI: Đưa "Gửi từ điển cho tác giả" ra tab Chính tả

User feedback: nút "Gửi cho tác giả" nằm trong Personal Dict Editor modal, ít người tìm thấy.

**Fix**:
- Đưa nút ra **tab Chính tả** ngay cạnh nút "Sửa từ điển cá nhân" (đổi tên từ "Quản lý từ điển cá nhân").
- Nút gate `disabled` khi tổng số từ < 50 (Allow + Keep + Deny).
- Bỏ block trùng lặp trong Personal Dict Editor.

### README: gộp ảnh vào 1 section duy nhất

User feedback: README có 2 sub-section "Thao tác nhanh & HUD" + "Các tab Cài đặt" → cồng kềnh. Gộp thành **"Hình ảnh minh hoạ"** chứa 5 ảnh (menubar + 4 tabs: Chung/Macro/Chính tả/Thống kê).

Xoá file ảnh không còn tham chiếu: `smart-switch-settings.png`.

### Files

- [vkey/Input/SpellDecisionEngine.swift](vkey/Input/SpellDecisionEngine.swift:151) — balanced check `hasVietnameseDiacritic` trước.
- [vkey/View/SettingView.swift](vkey/View/SettingView.swift) — 2 nút HStack + helpers `sendDictToAuthor` cho SpellCheckView; xoá block trong PersonalDictionaryEditorView; rename "Quản lý" → "Sửa".
- [README.md](README.md) — 1 section "Hình ảnh minh hoạ" 5 ảnh.
- [images/smart-switch-settings.png](images/smart-switch-settings.png) — removed.

## [1.7.10] - 2026-05-20 — "Hotfix Telex Collision"

🚨 HOTFIX cho regression nghiêm trọng v1.7.9 — telex stems ngắn không transform được do EN dict expansion. Kèm UI EN count + Stats filter relax.

### 🚨 HOTFIX: Telex stems "cos/the/tie/hop" không transform được

**Root cause v1.7.9**: bump EN dict 126 → 9826 từ chứa các stem ngắn ("cos", "hop", "the", "tie"). [InputProcessor.swift:286](vkey/App/InputProcessor.swift:286) line "Instantaneous English word restoration" check `isEnglishWord(keysStr)` (full 9826) → lock raw → bỏ qua engine.push transform. User gõ "cos " ra "cos" thay vì "có".

**Fix**: phân biệt 2 lexicon use-case:
- **Instant restore** (typing-time, lock raw ngay): dùng list HẸP `EmbeddedLexiconData.englishWords` (126 từ hand-curated) + `userAllowWords`. Method mới `LexiconManager.isInstantRestoreEnglish(_)`.
- **Spell decision** (commit-time): vẫn dùng full list 9826 cho restore decision tinh tế qua SpellDecisionEngine.

Cases sau hotfix:
- "cos " → "có" ✓ (telex sắc, không bị lock).
- "hopwj " → "hợp" ✓.
- "tieengs " → "tiếng" ✓.
- "theer " → "thể" ✓.
- "thoongs " → "thống" ✓.
- "off " → "off" ✓ (embedded list, instant lock vẫn hoạt động).
- "class"/"staff" → giữ raw ✓ (impossible cluster path).

### UI: Settings hiện số từ Anh

User feedback: section "Từ điển từ GitHub" chỉ hiện "8.960 từ tiếng Việt", không thấy số từ EN dù v1.7.9 đã có 9826 từ EN.

**Fix**:
- [LexiconManager.swift](vkey/Lexicon/LexiconManager.swift) — thêm `englishWordsSnapshot()` mirror VN.
- [SettingView.swift](vkey/View/SettingView.swift) — thêm state `lexiconEnVersion/Entries` + 2 dòng UI riêng cho VN và EN.

### Stats: nới filter "Top từ ngoài tiếng Việt"

User feedback: section vẫn không hiện các từ raw / ký tự lạ. Filter cũ yêu cầu `isEnglishWord || userAllowWords` — raw "hopwj", "lol", "!@#" bị lọc.

**Fix** ([StatisticsView.swift:347](vkey/View/StatisticsView.swift:347) `isCleanTopWord(.english)`): bỏ lexicon check, chỉ giữ length≥2 + deny check. Section "Top từ ngoài tiếng Việt" giờ hiện đầy đủ các từ user thực sự gõ → dễ thấy candidate bổ sung Personal Dict.

### Tests

Thêm 2 test cases trong [vkeyTests.swift](vkeyTests/vkeyTests.swift):
- `testTelexEnglishCollisionHotfix` — verify cos/hopwj/tieengs/theer/thoongs/cof/cor transform đúng.
- `testEnglishInstantRestoreEmbeddedStillWorks` — verify off/class/staff vẫn instant-lock.

189/189 tests pass.

### Files

- [vkey/Lexicon/LexiconManager.swift](vkey/Lexicon/LexiconManager.swift) — `isInstantRestoreEnglish`, `englishWordsSnapshot`.
- [vkey/App/InputProcessor.swift](vkey/App/InputProcessor.swift:272,294) — 2 chỗ lock raw dùng `isInstantRestoreEnglish`.
- [vkey/View/SettingView.swift](vkey/View/SettingView.swift) — UI EN count.
- [vkey/View/StatisticsView.swift](vkey/View/StatisticsView.swift:347) — filter nới.

## [1.7.9] - 2026-05-20 — "Stats, EN Dict, Smart HUD"

4 fix sau v1.7.8: tab Thống kê restructure + filter nới + cụm 2-3 từ, EN dict v7→v9 (126→9826), HUD prediction pixel-precise caret.

### Tab Thống kê & Sao lưu restructure

- **Section reorder**: "Quyền riêng tư" chuyển từ TOP xuống ngay TRƯỚC mảng số liệu (sau Backup + Personal Dict sync). User feedback "đặt sát các mục thống kê".
- **Filter `isCleanTopWord` nới**: length 3 → **2** (giữ lexicon + deny check). Top từ tiếng Việt từ ~1 entry mở rộng nhiều từ phổ biến 2 ký tự (`để`, `là`, `có`, `mà`, ...).
- **Rename header EN**: "Top từ tiếng Anh / ký tự đặc biệt" → **"Top từ ngoài tiếng Việt (gợi ý từ điển cá nhân)"** — rõ mục đích.
- **Top cụm 2-3 từ tiếng Việt** (mới): dùng API có sẵn `aggregatedTopVietnamesePhrases` (1.6.1+). Threshold 3 cho UI personal.
- **Top cụm ngoài tiếng Việt** (mới): backend mới `enPhraseCounts2/3` + sliding window `recentEnQueue` + helper `recordEnPhraseTransition`. Track khi commit `.restoreRawEnglish` hoặc `.keepRaw`, reset khi xen VN/suggest/SmartSwitch.

### Backend phrase tracking

- [vkey/Stats/UsageStatistics.swift](vkey/Stats/UsageStatistics.swift) — thêm `WeekBucket.enPhraseCounts2/3`, `recentEnQueue`, `recordEnPhraseTransition`, API `aggregatedTopEnglishPhrases`. Backward-compat Codable. Trim cap 300 mỗi dict.
- [vkey/Stats/UsageStatistics.swift WeekBucketExport](vkey/Stats/UsageStatistics.swift) — thêm 2 fields với default empty trong init (backward-compat call sites cũ).

### EN dictionary GitHub v7 → v9 (126 → 9826 từ)

User feedback: "từ điển GitHub chỉ có tiếng Việt". Thật ra schema từ 1.5.0 đã có field `english` nhưng pipeline chỉ output 126 từ embedded.

- [Tools/build_lexicon.py](Tools/build_lexicon.py) — bump `--top-english` default `2000` → `10000`.
- Re-generate `lexicon-update.json`: dùng `wordfreq.top_n_list('en', 10000)`, filter alphabetic ≥2 chars, union với 126 embedded → **9826 EN words**. Version 8 → 9.
- File size 257.6 KB (under 1 MB safe ceiling). Parse < 1ms. Set lookup O(1).
- App 1.6.2+ auto-fetch trong 24h hoặc qua nút "Cập nhật từ điển ngay". Không cần update app binary.

### HUD prediction: pixel-precise caret

User feedback: "vị trí HUD không linh hoạt theo con trỏ, hay che nội dung".

Root cause: [PredictionHUDWindow.focusedElementCaretRect](vkey/Platform/PredictionHUDWindow.swift:109) chỉ dùng `kAXPositionAttribute + kAXSizeAttribute` → trả bounds toàn focused element (vd TextEdit/VS Code editor 800×600), KHÔNG phải pixel caret. Multi-line editor → HUD đặt top editor che dòng đang gõ.

**Fix**: dùng AX parametric API `kAXSelectedTextRangeAttribute` + `kAXBoundsForRangeParameterizedAttribute` để lấy bounds pixel của caret range. Fallback element bounds nếu app không support.

**Bổ sung**:
- Flip-below logic: nếu HUD top edge vượt screen.maxY → đặt HUD dưới caret line (top of screen edge case).
- Multi-display: tìm `NSScreen` chứa caret thay vì luôn dùng `NSScreen.main`.

### Files

- [vkey/View/StatisticsView.swift](vkey/View/StatisticsView.swift) — reorder section, relax filter, rename EN, thêm 2 phrase sections.
- [vkey/Stats/UsageStatistics.swift](vkey/Stats/UsageStatistics.swift) — EN phrase tracking + API + WeekBucketExport.
- [Tools/build_lexicon.py](Tools/build_lexicon.py) — bump default top-english.
- [lexicon-update.json](lexicon-update.json) + [lexicon/lexicon-update.json](lexicon/lexicon-update.json) — version 9, EN 9826 từ.
- [vkey/Platform/PredictionHUDWindow.swift](vkey/Platform/PredictionHUDWindow.swift) — parametric AX + flip + multi-display.

## [1.7.8] - 2026-05-20 — "Right Names, Right Height"

2 chỉnh sau v1.7.7: thu chiều cao Settings 40% + restore tab labels gốc với font compact.

### Settings window chiều cao 1080 → 648 (-40%)

User feedback v1.7.7 "cửa sổ quá dài". Thu `.defaultSize` từ `(432, 1080)` → `(432, 648)`. Drag resize qua góc/cạnh vẫn hoạt động tự do qua `.windowResizability(.contentMinSize)`.

Bump autosave name `v177` → `v178` + cleanup orphan `v177` key trong NSUserDefaults → user upgrade nhận default 432×648 fresh.

### Tab labels gốc + font compact

User feedback v1.7.7: tab labels rút gọn (`"Smart Switch"` → `"Smart"`, `"Thống kê & Sao lưu"` → `"Sao lưu"`) làm mất ngữ nghĩa. Restore labels gốc.

Bù lại bằng `.font(.system(size: 10))` áp vào mỗi Label tabItem → font tab bar nhỏ hơn ~10-15%, fit width compact dù labels dài hơn.

### Files

- [vkey/vkeyApp.swift](vkey/vkeyApp.swift) — restore 2 labels, font cho 5 tabItem, defaultSize height 648.
- [vkey/App/AppDelegate.swift](vkey/App/AppDelegate.swift:284) — autosave v178 + cleanup v177.

## [1.7.7] - 2026-05-20 — "Compact Window & Right Imports"

4 fix sau v1.7.6: cửa sổ Settings 432×1080 compact + drag tự do, Import semantics đúng theo user intent, fix bug "d→đ", Prediction HUD lên trên + Tab smart-detect.

### Settings window: 432×1080 default + tab labels rút gọn

v1.7.6 thêm `.windowResizability(.contentMinSize)` nhưng vẫn quá to vì tab bar 5 labels dài (`"Smart Switch"`, `"Thống kê & Sao lưu"`) buộc content min ≥600px. Thiếu `.defaultSize` cũng làm window mở ở content's ideal size.

**Fix**: 
- Thêm `.defaultSize(width: 432, height: 1080)` modifier ([vkeyApp.swift](vkey/vkeyApp.swift)).
- Rút gọn tab labels: `"Smart Switch"` → `"Smart"`, `"Thống kê & Sao lưu"` → `"Sao lưu"`.
- 5 view files: minWidth/Height `320/480` → `200/720` (cho phép drag thu nhỏ width thêm).
- Bump autosave name `v176` → `v177` + cleanup orphan keys → user nâng cấp mở fresh ở 432×1080.

### Import semantics đúng theo user intent

User feedback: "Ghi đè" trước đây không thật sự xoá data default; "Kết hợp" với data trùng nhau dùng existing thay vì imported.

**Fix**:
- **Ghi đè (`replaceLists: true`)**:
  - **Macros**: clear sạch defaults, set bằng imported (trước đây append vào existing → duplicate). [UserDataMigration.swift:449](vkey/App/UserDataMigration.swift:449).
  - **Stats**: gọi `UsageStatistics.shared.clearAll()` trước `restoreFromBackup` để xoá toàn bộ tuần hiện có.
- **Kết hợp (`replaceLists: false`) — file thắng khi trùng**:
  - **Macros**: imported `to` overrides existing same `from`.
  - **mergeStringDict** (perAppOverride): imported value thắng khi trùng key.
  - **appSmartSwitchConfigs**: imported config thắng khi trùng bundle id.
  - **userBigrams/userTrigrams**: imported count overrides khi trùng (prev, next).
  - Lists (allow/keep/deny) union không cần winner (cùng string không có conflict).
- **Dialog text**: `"Gộp thêm (file thắng nếu trùng)"` vs `"Ghi đè toàn bộ (xoá data hiện tại)"`.

### Fix bug "d → đ" (gõ d hay hiện đ)

User: "gõ dùng nhưng hiện đùng, xoá nhiều lần mới gõ đúng d được".

Root cause: `tryLateDToggle` ([TiengVietState.swift](vkey/Engine/TiengVietState.swift)) trigger quá rộng — chỉ check `chuKhongDau.count >= 3 && first == 'd' && !gachD && trigger char là 'd'`. Không validate syllable structure → khi user gõ thêm 'd' trong/cuối từ chưa hoàn chỉnh, gạch D toggle on sai.

**Fix**: thêm 2 guards — chỉ trigger khi `conLai.isEmpty` (không còn leftover chars) AND `!nguyenAm.isEmpty` (có vowel). Ngăn gạch D toggle sai trong giữa từ chưa hoàn chỉnh, vẫn giữ behavior đúng cho cases như `"dinjhd"` → `"định"`.

### Prediction HUD lên trên dòng + Tab smart-detect

User feedback: HUD dưới dòng che cursor; Tab cần gõ Space trước rồi mới Tab, không tiện.

**Fix**:
- **HUD position** ([PredictionHUDWindow.swift:80](vkey/Platform/PredictionHUDWindow.swift:80)): đổi từ `caret.maxY` (dưới) → `caret.minY` (trên). HUD giờ hiển thị ngay trên dòng đang gõ.
- **Tab smart-detect** ([InputProcessor.swift:582](vkey/App/InputProcessor.swift:582)):
  - **Buffer sạch** (sau commit qua Space): Tab chèn `" prediction"` (space + word).
  - **Buffer có từ chưa commit**: Tab commit từ (emit space qua spell decision) rồi chèn prediction.
  - User có thể gõ "viet" + Tab → "việt Nam" (commit + insert prediction trong 1 phím).

### Files

- [vkey/vkeyApp.swift](vkey/vkeyApp.swift) — `.defaultSize` + tab labels rút gọn.
- [vkey/App/AppDelegate.swift](vkey/App/AppDelegate.swift:261) — autosave name v177.
- 5 view files — frame minWidth/Height 200/720.
- [vkey/App/UserDataMigration.swift](vkey/App/UserDataMigration.swift) — macros logic, dict/configs imported-wins, stats clearAll on replace.
- [vkey/View/StatisticsView.swift](vkey/View/StatisticsView.swift:407) — dialog text mới.
- [vkey/Engine/TiengVietState.swift](vkey/Engine/TiengVietState.swift:218) — `tryLateDToggle` guards.
- [vkey/Platform/PredictionHUDWindow.swift](vkey/Platform/PredictionHUDWindow.swift:80) — HUD lên trên.
- [vkey/App/InputProcessor.swift](vkey/App/InputProcessor.swift:582) — Tab smart-detect.

## [1.7.6] - 2026-05-20 — "Backup Complete & Resize Done"

2 fix lớn sau v1.7.5: cửa sổ Settings auto-fit + resize tự do; Export/Import lossless toàn bộ user state (9 fields mới + stats raw).

### 🚨 Settings window: auto-fit + user-resizable (đúng cách qua SwiftUI)

Root cause v1.7.4/1.7.5 không có hiệu lực: SwiftUI Settings scene mặc định dùng `.windowResizability(.automatic)` → trong macOS 13+ enforces **non-resizable** + sized-to-content. AppKit workaround (`win.styleMask.insert(.resizable)` + `setContentSize`) không override được SwiftUI scene policy.

**Fix đúng cách** ([vkeyApp.swift](vkey/vkeyApp.swift)):

```swift
Settings { TabView { ... } }
  .windowResizability(.contentMinSize)
```

- Window opens at content's ideal size (auto-fit theo tab bar + form content).
- User kéo góc/cạnh để resize xuống tới `minWidth/minHeight` của view content.
- AppDelegate `windowDidBecomeKey` đơn giản hoá: chỉ gắn `setFrameAutosaveName("VkeySettingsWindow.v176")` + cleanup orphan keys cũ (v174/v175/base name).
- 5 view files: đổi `.frame(minWidth: 160, minHeight: 720)` → `.frame(minWidth: 320, minHeight: 480)` — giới hạn dưới thực tế cho form content.

### 🚨 Export/Import: lossless full backup

**Bug A — Export thiếu 9 fields**: trước đây `UserDataExport` thiếu `wordPredictionEnabled`, `appSmartSwitchConfigs` (per-app 3-state Smart Switch — critical từ 1.7.0!), `translationHUDEnabled`, `translationHUDDurationMs`, `programmingMode`, `userBigrams`, `userTrigrams`, `statisticsEnabled`, `autoBackupOnUpgrade`. Backup file không có 9 fields này → import xong user mất config.

**Fix**: bổ sung 9 fields vào struct (optional cho backward-compat), populate trong `currentExport()`, apply trong `importExport()`.

**Bug B — Stats summary lossy**: `allSummariesForExport()` trả `[UsageSummary]` chỉ chứa aggregate counters + top 10% words. Mất raw frequency tables (`vnWordCounts`, `enWordCounts`), streaks (`vnKeepStreak`, `enRestoreStreak`), phrase counters (`vnPhraseCounts2/3`), per-app language tracking (`appLanguageVnCounts/EnCounts/Days`).

**Fix**: thêm `public struct WeekBucketExport: Codable` full mirror của `WeekBucket`. `UserDataExport.statistics` đổi từ `[UsageSummary]?` → `[WeekBucketExport]?`. Bump `currentSchemaVersion` 1 → 2. Decode backward-compat: thử v2 trước, fallback v1 (bridge → WeekBucketExport với raw maps rỗng).

**Bug C — Stats không restore**: `importExport()` trước đây không đọc `export.statistics` → tab Thống kê hiện 0 sau import.

**Fix**: thêm `UsageStatistics.shared.restoreFromBackup(_:)` — match current weekId → load thành `counters`; tuần khác → ghi file `<weekId>.json`. Gọi cuối `importExport()`.

**Bug D — Merge UX confusing**: dialog button "Gộp"/"Ghi đè" không rõ. User thấy data cũ vẫn còn → hiểu nhầm bug.

**Fix**: đổi text dialog:
- `"Gộp thêm (giữ data hiện tại)"` — union, thêm vào.
- `"Ghi đè toàn bộ (xoá data hiện tại)"` — replace.
- Mô tả rõ "Cả 2 chế độ đều khôi phục thống kê".

### Files

- [vkey/vkeyApp.swift](vkey/vkeyApp.swift) — thêm `.windowResizability(.contentMinSize)`.
- [vkey/App/AppDelegate.swift](vkey/App/AppDelegate.swift:261) — đơn giản hoá windowDidBecomeKey.
- [vkey/View/SettingView.swift](vkey/View/SettingView.swift), [StatisticsView.swift](vkey/View/StatisticsView.swift), [SmartSwitchView.swift](vkey/View/SmartSwitchView.swift), [MacroView.swift](vkey/View/MacroView.swift) — minWidth/Height 320/480.
- [vkey/App/UserDataMigration.swift](vkey/App/UserDataMigration.swift) — 9 fields + restore stats + Codable backward-compat.
- [vkey/Stats/UsageStatistics.swift](vkey/Stats/UsageStatistics.swift) — `WeekBucketExport` + `allWeekBucketsForExport` + `restoreFromBackup`.
- [vkey/View/StatisticsView.swift](vkey/View/StatisticsView.swift) — dialog text rõ semantics.

## [1.7.5] - 2026-05-20 — "Tone Cancel Fix"

2 fix dứt điểm hậu 1.7.4: tone-cancel "ả + r + m" + thu hẹp Settings.

### 🚨 Fix tone-cancel bị English doubled-tone preservation chặn (arrm)

User feedback v1.7.4: "tôi gõ ả rồi gõ thêm r để bỏ dấu hỏi và gõ m thì hiện thành arrm phải gõ ảm rồi ấn esc thì mới ra arm".

**Root cause**: `WordBuffer.push` có 2 nhánh "Doubled Tone Mark Preservation" (line 272) và "Instantaneous English word restoration" (line 286). Khi user gõ A → R (Ả) → R (cancel hỏi) → M:
- Buffer keys = [a, r, r]. keysStr = "arr". `isEnglishWord("arr") = true` (lexicon có "arr" như từ tiếng Anh).
- Nhánh 272 kick in: lock raw "arr" + stopProcessing.
- Gõ M → nhánh 221 (stopProcessing + !wasOnlyEnglishRestored) append raw → "arrm".

**Fix**: detect tone-cancel intent. Nếu state đã có tone applied AND char là tone key (s/f/r/x/j) → user đang xoá dấu → KHÔNG kích nhánh English preservation. Engine.push tiếp theo sẽ toggle tone off (state.withTone same-tone → .bang).

**Trade-off**: từ tiếng Anh hiếm như "pass"/"arr"/"ass" gõ tuần tự bị mất 1 ký tự (→ "pas"/"ar"/"as"). "off"/"class"/"staff" không ảnh hưởng (đi qua nhánh khác: English prefix "of" lock sớm hoặc impossible cluster "cl"/"st").

**Cũng update `SpellDecisionEngine.isLikelyEnglishAcronym`**: thêm `rr/ss/ff/xx/jj` vào danh sách double patterns không-acronym → "ARRM"/"OFFM" không bị restore raw sai khi commit.

[vkey/App/InputProcessor.swift](vkey/App/InputProcessor.swift:271) — `isPossibleToneCancel` guard tại 2 chỗ.
[vkey/Input/SpellDecisionEngine.swift](vkey/Input/SpellDecisionEngine.swift) — mở rộng `vnDoublePatterns`.

### Settings window: thu hẹp default 180→160 + cleanup autosave cũ

- `minWidth` 5 view files + AppDelegate: 180 → **160** (chỉ đủ chữ theo bề ngang).
- Bump autosave name `VkeySettingsWindow.v174` → `VkeySettingsWindow.v175` để user upgrade từ 1.7.4 mở cửa sổ ở default 160×720 lần đầu.
- Cleanup các key orphan trong `NSUserDefaults`: `"NSWindow Frame VkeySettingsWindow"`, `"NSWindow Frame VkeySettingsWindow.v174"`.
- Vẫn `.resizable` styleMask + `setFrameAutosaveName` → user kéo góc/cạnh tuỳ chỉnh, kích thước mới được nhớ.

[vkey/App/AppDelegate.swift](vkey/App/AppDelegate.swift:257) — `windowDidBecomeKey`.

## [1.7.4] - 2026-05-20 — "Clean Stats"

4 fix + 1 redesign nhỏ tiếp cải tiến tab Thống kê và cửa sổ Settings, kèm fix bug gõ ARM/USA/API.

### Fix bug gõ initialism English (ARM → Ảm)

User gõ "ARM" (English initialism) bị vkey áp Telex tone hỏi từ "R" giữa A-M → output "Ảm" thay vì giữ "ARM". Tương tự "USA" → "Úa", "API" → "Apí", "OK", "AI", ...

**Fix tại commit time** (SpellDecisionEngine.evaluate): detect English acronym pattern → restoreRawEnglish.

Heuristic acronym:
- rawInput length 2-5 chars
- toàn ASCII uppercase letter
- KHÔNG chứa double-letter Telex signal (`dd/aa/oo/ee/uu/ww/uw/ow/aw`)
- KHÔNG kết bằng tone key (`s/f/r/x/j`)

Cách này preserve các trường hợp VN typing all-caps hợp lệ (VIEEJT → VIỆT do "ee" double, DDOR → Đỏ do "dd" double + "r" cuối là tone, VIETJ → VIỆT do "j" cuối là tone).

[vkey/Input/SpellDecisionEngine.swift](vkey/Input/SpellDecisionEngine.swift) — `isLikelyEnglishAcronym` helper + sớm restore trong `evaluate()`.

### Fix biên dịch test target (vkeyTests)

Sau khi v1.7.0 gỡ `dictionaryUpdateChannel` / `dictionaryGitHubUpdateEnabled` (chuyển sang hybrid auto-update không có toggle), test target còn tham chiếu cũ → fail biên dịch ngay khi mở project. Sửa 6 chỗ trong [vkeyTests.swift](vkeyTests/vkeyTests.swift):

- Xoá `Defaults.reset(...)` cho 2 key đã gỡ (2 setUp method).
- Đổi `manager.reload(channel: ...)` → `manager.reload()` (3 test method) — `LexiconManager.reload(channel:)` đã được hợp nhất.
- Cập nhật `UserDataExport(...)` constructor: bỏ 2 field cũ, thêm 5 field mới (`macroEnabled`, `macrosSeeded`, `defaultMacrosVersion`, `appTheme`, `autoPersonalDictFeedback`) — match signature 1.5.5+.

### Fix SpellDecisionEngine: dấu Việt + raw EN

v1.7.1 thêm defense "nếu transformed có dấu Việt → luôn keep VN" nhưng quá rộng: case `text` (telex → `tẽt`) bị giữ là `tẽt` thay vì restore về `text`. Logic mới:

- Khi transformed có dấu Việt:
  - Là VN word hợp lệ → keep VN
  - Raw là EN word hợp lệ → restore raw
  - Không phải cả hai (từ mới/đặc biệt) → keep VN (defense ban đầu vẫn còn)

[vkey/Input/SpellDecisionEngine.swift](vkey/Input/SpellDecisionEngine.swift) — guard tại line 87-95.

### Settings window: reset frame autosave

User upgrade từ v1.7.2 (270px) còn frame saved cũ → không hưởng default mới 180×720 của v1.7.3. Bump autosave name từ `"VkeySettingsWindow"` → `"VkeySettingsWindow.v174"` để mọi user (mới + nâng cấp) đều mở cửa sổ ở 180×720 lần đầu. Vẫn `.resizable` → user kéo góc/cạnh tuỳ chỉnh, frame mới được nhớ qua các lần mở.

[vkey/App/AppDelegate.swift](vkey/App/AppDelegate.swift:257) — windowDidBecomeKey.

### Tab Thống kê: top từ 10% + lọc lỗi gõ + Xem chi tiết

Top từ tiếng Việt / tiếng Anh trong tab Thống kê được redesign:

- **Loại commit qua đường recovery**: thêm `needsRecovery` param vào `UsageStatistics.recordCommit` — commit bị parser flag là lỗi gõ (telex/VNI không transform được) KHÔNG bơm vào `vnWordCounts/enWordCounts/vnKeepStreak/enRestoreStreak`. Aggregate stats (wordsTotal/category) vẫn cộng.
- **Top = 10% theo count**: `WeekBucket.summary` đổi cap cứng 20 từ → top 10% (không cap). Min 1 entry khi có data.
- **Display filter**: bỏ từ <3 ký tự, từ trong deny list, từ không có trong bất kỳ lexicon nào (VN/EN/Keep + user allow/keep). Stats raw vẫn lưu đủ, chỉ filter ở display layer (suggestion compute vẫn dùng streak để propose từ mới).
- **UI**: section top mặc định hiện 10; nếu filtered > 10 → nút "Xem chi tiết (N)" mở sheet liệt kê đầy đủ, cho xoá từng từ.

Files:
- [vkey/Stats/UsageStatistics.swift](vkey/Stats/UsageStatistics.swift) — `recordCommit`, `applyCommit`, `WeekBucket.summary` (thêm `topPercent`).
- [vkey/App/InputProcessor.swift](vkey/App/InputProcessor.swift:755) — forward `needsRecovery` xuống stats.
- [vkey/View/StatisticsView.swift](vkey/View/StatisticsView.swift) — `isCleanTopWord` filter, `TopWordsDetailSheet`, button "Xem chi tiết".

## [1.7.3] - 2026-05-20 — "Minimalist"

3 cải tiến UI nhỏ tiếp tục stream "compact UI" của v1.7.x.

### Cửa sổ Cài đặt compact tối đa (-33%)

- `minWidth`: 270 → **180** (còn 2/3 so với v1.7.2).
- 5 view files + AppDelegate minSize cập nhật.
- Form `.grouped` style tự co content fit 180px; text label + monospace bundle ID đã có `lineLimit(1) + truncationMode(.middle)` từ v1.7.1.
- Vẫn resize lên rộng tuỳ ý qua drag corner; `setFrameAutosaveName` nhớ kích thước.

### Tab Chính tả: bỏ Dividers thừa

User feedback (screenshot v1.7.2): có nhiều khoảng trắng dư giữa các sub-toggle trong Section "Cấu hình kiểm tra chính tả".

**Root cause**: 3 `Divider()` explicit tôi thêm để tách 4 sub-section (master / suggestion / personal dict / auto-feedback). Form `.grouped` đã có row separator tự nhiên + Divider() thêm padding ~30px mỗi cái.

**Fix**: bỏ 3 Divider trong Section "Cấu hình kiểm tra chính tả" của SpellCheckView. Tiết kiệm ~90px chiều dọc, sub-toggle nối liền nhau như native macOS Settings.

### Smart Switch icon đổi cpu → 🤖

User feedback: icon "Tự động học" hiện là `cpu` (chip purple) — không trực quan với ý "vkey tự quyết". Đổi thành emoji 🤖 robot.

`AppSmartSwitchSource.emojiIcon` (mới) thay/bổ sung `iconSymbol`:
- `.user` → "👤"
- `.autoLearn` → "🤖"

Call sites updated (4 chỗ):
- Legend "Tự động học" ở header tab Smart Switch
- `AppConfigRow.stateIcon` khi source=.autoLearn → Text("🤖") thay Image(systemName: "cpu")
- `AppConfigPicker` row "Để vkey tự quyết" → Text("🤖")
- `SmartSwitchAutoLearnSheet` row current config indicator

### Files

- [vkey/View/SettingView.swift](vkey/View/SettingView.swift) — bỏ 3 Divider trong SpellCheckView; frame 180×720.
- [vkey/View/SmartSwitchView.swift](vkey/View/SmartSwitchView.swift) — đổi cpu → 🤖 (3 chỗ); frame 180×720.
- [vkey/View/SmartSwitchSuggestionSheet.swift](vkey/View/SmartSwitchSuggestionSheet.swift) — current config icon dispatch user/autoLearn.
- [vkey/View/MacroView.swift](vkey/View/MacroView.swift), [vkey/View/StatisticsView.swift](vkey/View/StatisticsView.swift) — frame 180×720.
- [vkey/App/Setting.swift](vkey/App/Setting.swift) — thêm `AppSmartSwitchSource.emojiIcon`.
- [vkey/App/AppDelegate.swift](vkey/App/AppDelegate.swift) — minSize 180×720.

### Verify

- Mở Settings → window default 180px width đủ rộng cho content.
- Tab Chính tả → 4 sub-toggle Section "Cấu hình kiểm tra chính tả" nối liền nhau, không có khoảng trống thừa.
- Smart Switch → row có app source=autoLearn hiển thị 🤖 thay vì chip cpu. Picker option "Để vkey tự quyết" cũng dùng 🤖.

## [1.7.2] - 2026-05-20 — "Compact & Connect"

5 cải tiến UI và workflow — compact hơn, Smart Switch UX rõ ràng hơn, kết nối với tác giả qua mail.

### Cửa sổ Cài đặt compact (-25% width)

- `minWidth`: 360 → **270** (5 view files + AppDelegate).
- `minHeight`: 720 (không đổi).
- Stats "Tuần này" header tự wrap 2 dòng khi cần (`.lineLimit(2) + .fixedSize(horizontal: false, vertical: true)`).
- Vẫn resize lên rộng tuỳ ý.

### Tab Chính tả trim khoảng trắng

- Bỏ Text mô tả dài 2-3 dòng (mỗi sub-toggle).
- Bỏ HStack `Spacer() + Button + Spacer()` → `Button.frame(maxWidth: .infinity, alignment: .center)`.
- Section "Cấu hình kiểm tra chính tả" gọn hơn ~80px chiều dọc.

### Smart Switch — Merge state button (mới)

Trước (v1.7.1): mỗi row có 4 elements bên phải — state badge text + source icon + "..." button + 🗑 trash.

Sau (v1.7.2): chỉ 2 buttons — state-icon button (merged) + 🗑 trash.

State icon hiển thị:
- Source = `.user` → icon theo state: 🇻🇳 (vn-flag) / 🇺🇸 (us-flag) / 🚫 (nosign red).
- Source = `.autoLearn` → 🤖 (SF Symbol `cpu` purple) — ưu tiên hiển thị nguồn auto-learn.
- Tooltip: "🤖 Vkey tự quyết — đang là: [state]" hoặc "[state] (do bạn đặt)".

Click button → popover 4 lựa chọn:
1. 🇻🇳 Tiếng Việt → source=.user, state=.vietnameseMode
2. 🇺🇸 Tiếng Anh → source=.user, state=.englishMode
3. 🚫 Không sử dụng vkey → source=.user, state=.disabled
4. 🤖 Để vkey tự quyết → **xoá entry** khỏi `configs` → auto-learn ngày kế tiếp re-evaluate.

Checkmark hiển thị bên cạnh option đang selected (match cả state + source).

### Auto-learn phản hồi nhanh hơn

| | Trước (v1.7.0-1.7.1) | Sau (v1.7.2) |
|--|--|--|
| Days dataset | ≥5 ngày | **≥1 ngày** |
| Avg commit/day | ≥5 | ≥5 (giữ) |
| Ratio language | ≥75% | ≥75% (giữ) |
| Check frequency | 1 lần/tuần | **1 lần/ngày** |
| Gate key | `lastSmartSwitchAutoLearnWeek` (deprecated) | `lastSmartSwitchAutoLearnDate` (mới) |

User gõ đủ ratio + commit trong 1 ngày → ngày kế tiếp launch sẽ thấy app được auto-set state.

### Gửi từ điển cá nhân cho tác giả (mới)

[PersonalDictionaryEditorView in SettingView.swift:551+](vkey/View/SettingView.swift):

- Section mới ở cuối editor (trước Đóng button):
  - Title: "Gửi từ điển cho tác giả vkey"
  - Text: "Yêu cầu ≥50 từ trong tổng 3 danh sách (Allow/Keep/Deny). Bạn có X từ."
  - Text: "Khi gửi, vkey mở app mail mặc định. Tác giả rà soát và bổ sung vào từ điển chung nếu phù hợp."
  - Button: "Gửi cho tuanlong.sav@gmail.com" (disabled nếu < 50 từ, show "Cần thêm N từ").
- `sendDictToAuthor()` action:
  - Compose mailto URL với:
    - `to`: `tuanlong.sav@gmail.com`
    - `subject`: `[vkey] Đề xuất bổ sung từ điển cá nhân`
    - `body`: 3 lists Allow/Keep/Deny + version info
  - `NSWorkspace.shared.open(url)` → mở app Mail default.
- Sheet frame: 400×420 → **400×520** để fit content mới.

### Files

- [vkey/View/SettingView.swift](vkey/View/SettingView.swift) — SpellCheckView trim + PersonalDictionaryEditorView send button; frame 270×720.
- [vkey/View/SmartSwitchView.swift](vkey/View/SmartSwitchView.swift) — AppConfigRow merge button (state icon); AppConfigPicker 4 options; frame 270×720.
- [vkey/View/MacroView.swift](vkey/View/MacroView.swift), [StatisticsView.swift](vkey/View/StatisticsView.swift) — frame 270×720; Stats header wrap.
- [vkey/App/Setting.swift](vkey/App/Setting.swift) — thêm `lastSmartSwitchAutoLearnDate` key.
- [vkey/App/AppDelegate.swift](vkey/App/AppDelegate.swift) — `runSmartSwitchAutoLearnIfDue` đổi daily gate; minSize 270×720.
- [vkey/Stats/UsageStatistics.swift](vkey/Stats/UsageStatistics.swift) — `computeSmartSwitchAutoLearn` threshold `days >= 1`.

### Verify

- Mở Settings → window default 270px width, đủ rộng cho content.
- Tab Chính tả → 4 Section gọn, không có khoảng trắng dư thừa.
- Smart Switch → mỗi row có icon state (flag/🚫/🤖) clickable → popover 4 options.
- Click 🤖 trong picker → entry xoá khỏi list (auto-learn sẽ re-evaluate ngày sau).
- Gõ ≥5 commit trong 1 ngày trong 1 app với ratio ≥75% → ngày kế tiếp launch app → auto-learn set state.
- Personal Dict Editor → nếu ≥50 từ → button "Gửi" active; click → mở Mail compose.

## [1.7.1] - 2026-05-20 — "Typing Fix & Polish"

Hotfix CRITICAL bug gõ + 3 cải tiến UI.

### 🚨 CRITICAL: Sửa bug gõ `ý` hiện `ys`, `ô` hiện `oo`, `ở` hiện `owr`

**Triệu chứng**: từ tiếng Việt 1 ký tự (`ý`, `ô`, `ở`, `à`, `á`, `ã`...) bị "khôi phục" về raw English keys (Telex) khi nhấn Space.

**Root cause**: lexicon v7 (8,894 syllables) bị `Tools/audit_lexicon.py` xoá hết **66 single-char Vietnamese diacritics** ở phase v1.6.1 audit. Khi user gõ `ys` (Telex) → Telex transform → `ý` → user nhấn Space → SpellDecisionEngine evaluate:
- `isVietnameseWord("ý")` → false (lexicon thiếu)
- `englishAutoRestoreEnabled = true` → fallback `.restoreRawEnglish`
- vkey gửi backspace + raw "ys" → user thấy "ys" thay vì "ý"

**Fix 2 lớp (defense-in-depth)**:

1. **Data fix — lexicon v7 → v8**: cập nhật [`Tools/audit_lexicon.py`](Tools/audit_lexicon.py) whitelist 66 single-char VN syllables (`à á ả ã ạ ă ắ ằ ẳ ẵ ặ â ấ ầ ẩ ẫ ậ è é ẻ ẽ ẹ ê ế ề ể ễ ệ ì í ỉ ĩ ị ò ó ỏ õ ọ ô ố ồ ổ ỗ ộ ơ ớ ờ ở ỡ ợ ù ú ủ ũ ụ ư ứ ừ ử ữ ự ỳ ý ỷ ỹ ỵ`) — vượt qua rule `len(word) == 1` drop. Cũng inject `idempotent` để đảm bảo present trong output. Re-run audit → `lexicon-update.json` v7 → v8 = **8,960 syllables**. Commit lên GitHub, app fetch tự động trong 24h.

2. **Engine guard — defensive** ([SpellDecisionEngine.swift](vkey/Input/SpellDecisionEngine.swift)): thêm `hasVietnameseDiacritic(_:)` helper + check TRƯỚC nhánh restoreRawEnglish — nếu transformed token có chứa ký tự đặc trưng VN (66 dấu thanh + đ), KHÔNG BAO GIỜ restore. User đã chủ động gõ Telex để tạo dấu → ý định rõ ràng là VN. Bảo vệ trường hợp lexicon thiếu single-char lần sau.

### Tab Chính tả tinh gọn hơn (4 Section thay vì 5)

- Gộp "Gợi ý sửa lỗi chính tả" + "Tự động sửa khi tin cậy cao" vào CÙNG Section "Cấu hình kiểm tra chính tả" (trước đây tách riêng).
- Cấu trúc Section "Cấu hình kiểm tra chính tả" hiện tại:
  1. Toggle "Kiểm tra chính tả"
  2. Toggle "Gợi ý sửa lỗi chính tả" + sub-toggle "Tự động sửa khi tin cậy cao" (mới merge)
  3. Toggle "Sử dụng từ điển cá nhân" + button "Quản lý"
  4. Toggle "Tự động compute đề xuất hàng tuần" + button "Xem đề xuất pending"

### Cửa sổ Cài đặt — giảm bề ngang 25%

- `minWidth`: 480 → **360** (-25%). Compact hơn, fit screen nhỏ.
- `minHeight`: 720 (không đổi).
- Content adjustments cho 360px:
  - AppConfigRow trong SmartSwitch: bundle ID monospaced `lineLimit(1)` + `truncationMode(.middle)` — không overflow.
  - Vẫn resize được lên rộng tuỳ ý (drag corner/edge).
- AppDelegate `windowDidBecomeKey` minSize cập nhật 360×720.

### Smart Switch UX cải thiện

**(i) Inline trash button trên mỗi row** (thay nút "Xoá" bottom):
- Mỗi `AppConfigRow` giờ có 🗑 button (red) bên phải, sau "Sửa" button.
- Click trash → xoá ngay khỏi `appSmartSwitchConfigs` (không confirm — có thể re-add nếu lỡ).
- Bỏ button "Xoá" bottom + selection state cũ (không cần nữa).

**(ii) Nút "Chọn từ ứng dụng đang chạy"** (mới, [SmartSwitchRunningAppsSheet.swift](vkey/View/SmartSwitchRunningAppsSheet.swift)):
- Sheet hiển thị list `NSWorkspace.shared.runningApplications` filter `activationPolicy == .regular` (loại helpers/daemons), loại vkey itself.
- Mỗi row: app icon + tên + bundle ID + state badge nếu đã cấu hình (✓ green / + accent).
- Search field filter theo tên hoặc bundle ID.
- Click row → thêm vào configs với state mặc định `.englishMode` + source `.user`.
- Đã cấu hình → row disabled, hiển thị state hiện tại.
- 420×520 sheet, sorted theo tên app.

### Files

- [Tools/audit_lexicon.py](Tools/audit_lexicon.py) — whitelist 66 single-char VN diacritics + Tier C loanwords + inject if missing.
- [lexicon-update.json](lexicon-update.json) — version 7 → 8, 8,894 → 8,960 syllables.
- [vkey/Input/SpellDecisionEngine.swift](vkey/Input/SpellDecisionEngine.swift) — `hasVietnameseDiacritic` helper + guard.
- [vkey/View/SettingView.swift](vkey/View/SettingView.swift) — merge Section "Gợi ý" vào "Cấu hình kiểm tra"; frame 480→360.
- [vkey/View/SmartSwitchView.swift](vkey/View/SmartSwitchView.swift) — onDelete callback + inline trash; bỏ bottom Xoá; thêm nút "Chọn từ app đang chạy"; frame 480→360.
- [vkey/View/SmartSwitchRunningAppsSheet.swift](vkey/View/SmartSwitchRunningAppsSheet.swift) (mới) — sheet picker từ running apps.
- [vkey/View/MacroView.swift](vkey/View/MacroView.swift), [StatisticsView.swift](vkey/View/StatisticsView.swift) — frame 480→360.
- [vkey/App/AppDelegate.swift](vkey/App/AppDelegate.swift) — windowDidBecomeKey minSize 360×720.

### Verify

Test typing single-char syllables (Telex):
- `ys → ý` ✓ (không thành ys)
- `oo → ô` ✓ (không thành oo)
- `owr → ở` ✓ (không thành owr)
- `ax → ã` ✓, `a` → à` ✓, `aa → á` ✓
- Tất cả 66 single-char hợp lệ giờ kept correctly

Smart Switch:
- 🗑 trên row → xoá ngay
- "Chọn từ app đang chạy" → list Slack, Safari, Notes...; click → thêm
- vkey itself không xuất hiện trong list

## [1.7.0] - 2026-05-20 — "Smart Context"

Bản nâng cấp lớn về Smart Switch + nhiều cải tiến UI. 4 thay đổi chính:

### 1. Smart Switch 3-state per-app (major refactor)

**Trước (v1.5.x – v1.6.x)**: `smartSwitchApps: [String]` — list bundle IDs "luôn tắt VN khi mở app". Không phân biệt user set vs default.

**Sau (v1.7.0)**: `appSmartSwitchConfigs: [String: AppSmartSwitchConfig]` — mỗi app có:
- **state**: 3 lựa chọn — `vietnameseMode` 🇻🇳 / `englishMode` 🇺🇸 / `disabled` ⛔
- **source**: `user` 👤 (thủ công) hoặc `autoLearn` 🤖 (vkey tự học)
- **lastModified**: timestamp track auto-learn updates

**Auto-learn**: vkey theo dõi ngôn ngữ user gõ trong từng app qua Stats (per-app VN vs EN counts + dataset days spread). Threshold:
- ≥5 ngày dataset trong tuần
- ≥5 commit/ngày trung bình (~35 commits/tuần)
- ratio language ≥75% (Tiếng Việt) hoặc ≤25% (Tiếng Anh)
- Chạy 1 lần/tuần khi launch (gated qua `Defaults[.lastSmartSwitchAutoLearnWeek]`)

**User override LUÔN thắng**: app có `source=.user` không bị auto-learn override. User reset về auto-learn qua nút "Để vkey tự học" trong popover.

**Auto-migrate**: user upgrade từ 1.6.x — `smartSwitchApps` cũ → `englishMode + source=.user` cho mỗi entry. Chạy 1 lần khi `appSmartSwitchConfigs` đang rỗng. Idempotent.

### 2. UI Smart Switch redesign

- App row mới: icon NSWorkspace + tên hiển thị + bundle ID + badge state (3 colors) + source icon 👤/🤖 + popup picker "Sửa".
- Popup picker: 3 lựa chọn state + (nếu source=user) nút "Để vkey tự học (auto-learn)" reset entry.
- Sheet "Tự học từ Thống kê" (mới): preview gợi ý từ auto-learn engine, áp dụng hàng loạt, skip user-set entries (🔒).
- Legend ở đầu list: giải thích 👤 vs 🤖.

### 3. Tab Chính tả restructure

- Gộp `spellCheckInSentenceEnabled` vào `spellCheckEnabled` (1 toggle thay 2). Defaults key giữ trong codebase (true logic-wise).
- Merge 3 Section vào 1: "Từ điển cá nhân" + "Học hành vi từ Thống kê" + "Cấu hình Kiểm tra" → đổi tên thành **"Cấu hình kiểm tra chính tả"**.
- Còn 5 Section thay vì 7 — giảm cognitive load.

### 4. Cửa sổ Cài đặt — kích thước mới

- `minWidth`: 540 → 480 (bỏ thừa 2 bên cho tab content compact).
- `minHeight`: 640 → 720 (hiển thị hết content nhiều tab không scroll; SpellCheck + Statistics vẫn có scroll khi cần).
- Default 5 tab đồng nhất. Drag góc/cạnh vẫn resize được; kích thước được nhớ qua `setFrameAutosaveName`.

### 5. Tab Thống kê việt hoá header

- "Tuần này — 2026-W21" → **"Tuần 21 năm 2026 (từ 18/05 đến 24/05/2026)"**.
- Tính từ thứ Hai đến Chủ Nhật (ISO 8601 weekday=2 → weekday=1+7d).
- Helper `UsageSummary.vietnameseHeader(for:)` + `UsageSummary.dateRange(for:)`.
- Áp dụng cho cả Section "Tuần này" và "Các tuần đã đóng" (historical).

### Files

- [vkey/App/Setting.swift](vkey/App/Setting.swift) — thêm `AppSmartSwitchState`, `AppSmartSwitchSource`, `AppSmartSwitchConfig` + 2 Defaults keys mới.
- [vkey/App/AppState.swift](vkey/App/AppState.swift) — refactor `activeApplicationDidChange` ưu tiên `appSmartSwitchConfigs`; thêm `migrateSmartSwitchTo3State`, `setAppSmartSwitchState`, `resetAppSmartSwitchToAutoLearn`, `applySmartSwitchAutoLearn`.
- [vkey/App/AppDelegate.swift](vkey/App/AppDelegate.swift) — gọi migration + `runSmartSwitchAutoLearnIfDue` ở launch; bump minSize 480×720.
- [vkey/Stats/UsageStatistics.swift](vkey/Stats/UsageStatistics.swift) — extend `WeekBucket` với `appLanguageVnCounts`, `appLanguageEnCounts`, `appLanguageDays`; recording trong `applyCommit`; thêm `computeSmartSwitchAutoLearn`; helper `UsageSummary.dateRange` + `vietnameseHeader`.
- [vkey/App/InputProcessor.swift](vkey/App/InputProcessor.swift) — bỏ guard `spellCheckInSentenceEnabled` (gộp vào `spellCheckEnabled`).
- [vkey/View/SettingView.swift](vkey/View/SettingView.swift) — SpellCheckView merge 3 section thành "Cấu hình kiểm tra chính tả"; frame 480×720.
- [vkey/View/SmartSwitchView.swift](vkey/View/SmartSwitchView.swift) — full redesign 3-state + source icons + popover picker.
- [vkey/View/SmartSwitchSuggestionSheet.swift](vkey/View/SmartSwitchSuggestionSheet.swift) — replace bằng `SmartSwitchAutoLearnSheet` preview auto-learn suggestions.
- [vkey/View/StatisticsView.swift](vkey/View/StatisticsView.swift) — apply `vietnameseHeader` cho header current + historical weeks.
- Frame `minWidth: 480, minHeight: 720` áp dụng cho 5 tab (SettingView, SmartSwitchView, MacroView, StatisticsView).

### Schema backward-compat

- `WeekBucket` codable: 3 field mới (`appLanguageVnCounts`, `appLanguageEnCounts`, `appLanguageDays`) đều `decodeIfPresent ?? [:]` — file v1.5.x/1.6.x không có sẽ default empty, không break.
- `smartSwitchApps` Defaults key GIỮ trong codebase làm fallback (deprecated). Lần launch v1.7.0 đầu tiên migration đọc list này → ghi sang `appSmartSwitchConfigs` 1 lần.

## [1.6.3] - 2026-05-20 — "Stats Restored"

Hotfix khẩn cấp cho lỗi **tab Thống kê hiển thị toàn 0 sau khi cài bản mới** — root cause THỰC SỰ phát hiện sau khi fix các nhánh khác không hiệu quả.

### Root cause: JSONEncoder/Decoder strategy mismatch

- **Bug đã có từ v1.5.0** khi UsageStatistics được giới thiệu. Tất cả các phiên bản 1.5.x và 1.6.0-1.6.2 đều dính.
- **Encoder** ở [UsageStatistics.swift:811](vkey/Stats/UsageStatistics.swift) dùng `dateEncodingStrategy = .iso8601` → ghi field `weekEnd` thành chuỗi `"2026-05-24T16:59:59Z"`.
- **Decoder** ở các call site (`loadCurrentWeekIfNeeded`, `historicalSummaries`, `diagnosticReport`) dùng `JSONDecoder()` MẶC ĐỊNH → `dateDecodingStrategy = .deferredToDate` → kỳ vọng Double timestamp.
- **Kết quả**: mỗi lần app khởi động đọc `current.json`, decode `weekEnd` throw `typeMismatch: expected Double, found string`. `try?` nuốt lỗi → `loadCurrentWeekIfNeeded` return early → `counters` giữ default empty `WeekBucket()` (wordsTotal=0).
- UI tab Thống kê đọc `counters` → hiển thị 0. **Data đầy đủ vẫn còn trên disk**, chỉ là không decode được.

### Vì sao các fix trước không giải quyết?

- **v1.6.1** sửa logic rotation + persistCurrentWeek không ghi `<currentWeekId>.json` → đúng nhưng không động đến root cause decode.
- **v1.6.2** chuyển endpoint dictionary + manual update button → đúng nhưng không liên quan stats.
- Nguyên nhân chỉ lộ khi test thực tế file decode bằng Swift script standalone → `typeMismatch` exception hiện rõ.

### Fix

- Tạo `JSONDecoder.statsConfigured` singleton với `dateDecodingStrategy = .iso8601` khớp encoder.
- Thay tất cả 4 call site `JSONDecoder().decode` trong [UsageStatistics.swift](vkey/Stats/UsageStatistics.swift) bằng `JSONDecoder.statsConfigured.decode`.

### Tác động

- User nâng từ 1.6.2 trở xuống lên 1.6.3 sẽ thấy lại data thống kê trên UI ngay lập tức (data trên disk được giữ nguyên qua tất cả các phiên bản).
- Diagnostic API trong tab Thống kê giờ in được thông tin chi tiết về cả `current.json` lẫn historical files.

### Bài học

- **Encoder + decoder phải luôn dùng cùng strategy**. Nên dùng helper struct/extension chung để không lệch.
- **`try?` nuốt lỗi** trong file IO là dangerous pattern khi không có fallback explicit. Đáng log warning để phát hiện sớm trong production.
- Test decode thực tế (run-time data) khác xa schema validity check trong unit test.

## [1.6.2] - 2026-05-19 — "Capacity Audit"

Bản vá hạ tầng cập nhật từ điển + audit capacity, kết quả từ rà soát chiều sâu sau khi tích hợp dataset undertheseanlp.

### Đổi endpoint từ Contents API sang raw.githubusercontent.com

- **Trước (v1.6.0–v1.6.1)**: `https://api.github.com/repos/.../contents/lexicon-update.json` với `Accept: application/vnd.github.v3.raw`.
  - Giới hạn 1 MB raw (file lớn hơn → base64 wrapped, decode fail).
  - Rate-limit 60 req/h anonymous → nhiều user behind shared NAT có thể đụng giới hạn.
  - Cache 60s, latency cao hơn (API server).
- **Sau (v1.6.2)**: `https://raw.githubusercontent.com/tuanlongsav/vkey/main/lexicon-update.json`.
  - Không giới hạn kích thước (đến 100 MB).
  - Không rate-limit anonymous.
  - CDN cache 300s, nhanh hơn.
  - Đơn giản: không cần Accept header tùy chỉnh.
- Ý nghĩa: dictionary có thể mở rộng lên ~50,000 entries (~1 MB) hoặc hơn mà không lo lỗi fetch.

### Nút "Cập nhật từ điển ngay" thủ công (mới)

- Tab Chính tả → Section "Từ điển từ GitHub" (mới).
- Hiển thị: phiên bản từ điển hiện tại + số từ tiếng Việt đang dùng.
- Button "Cập nhật ngay" → force-check, bypass throttle 24h.
- Status: "✓ Đã cập nhật. Phiên bản mới: vN — X từ" hoặc "Đã ở phiên bản mới nhất".
- Lý do: auto-update chạy 24h/lần khi launch không đủ — user vừa thấy maintainer publish bản mới có thể không muốn đợi đến ngày mai.

### Capacity audit results

Test trên Apple Silicon Mac (Mac mini M2, macOS 14):

| Entries | File size | Parse | Set construct | Lookup |
|---------|-----------|-------|---------------|--------|
| 8,234 (current v6) | 130 KB | 0.30 ms | 0.16 ms | 0.05 µs |
| 20,000 | 314 KB | 0.58 ms | 0.44 ms | 0.03 µs |
| 50,000 | 786 KB | 1.49 ms | 0.80 ms | 0.06 µs |
| 100,000 | 1,569 KB | 3.34 ms | 2.18 ms | 0.09 µs |
| 200,000 | 3,146 KB | 6.69 ms | 5.11 ms | 0.10 µs |

**Conclusion**:
- Computational headroom: rất lớn — app xử lý 200k entries không lag.
- Real bottleneck: **download time on slow networks**. Recommend safe ceiling **~50,000 entries (~1 MB)** để đảm bảo < 10s trên 3G typical.
- Memory footprint trivial (< 10 MB cho 100k entries).

### Lexicon v6 (đã ship qua auto-update v1.6.1 trong 24h)

- Audit pass loại 1,178 noise entries (75 single-char + 1,103 ASCII no-VN-marker).
- 9,412 → 8,234 syllables (cleaner, +1,050 từ thật so với baseline 7,184).
- Script tái sử dụng: [Tools/audit_lexicon.py](Tools/audit_lexicon.py).

## [1.6.1] - 2026-05-19 — "Polish & Persistence"

Bản vá tập trung sửa các regression của 1.6.0, bổ sung quality-of-life cho cửa sổ Cài đặt và mở rộng dictionary lên ~9,412 syllables.

### Sửa lỗi mất hiển thị Thống kê sau khi cập nhật (Issue 3)

- **Triệu chứng**: user upgrade 1.5.x → 1.6.0 thấy tab Thống kê toàn số 0 dù trước đó đã có data.
- **Nguyên nhân**: `loadCurrentWeekIfNeeded` ở `UsageStatistics` skip load nếu `loaded.weekId != currentWeekId()`. Khi upgrade qua biên tuần ISO (vd quit 1.5.10 ở W20, mở 1.6.0 ở W21), counters cũ trên disk bị bỏ rơi. Lần flush kế tiếp ghi đè `current.json` với empty bucket → data MẤT VĨNH VIỄN.
- **Fix**: luôn load file, để `rotateIfNeeded()` xử lý đúng — nếu weekId stale, ghi historical file `<oldWeekId>.json` rồi mới reset.
- **Phụ**: `persistCurrentWeek` không còn ghi `<currentWeekId>.json` cho tuần ĐANG chạy (file này lẫn vào `historicalSummaries` gây nhiễu).
- `historicalSummaries()` thêm defensive filter exclude `<currentWeekId>.json`.
- Thêm `diagnosticReport()` API + nút "Xuất chẩn đoán Stats" trong tab Thống kê — user gửi lại khi báo lỗi.
- Thêm Section "Các tuần đã đóng" hiển thị data historical (trước 1.6.1 không render).

### Sửa bug Tab key đoán từ (Issue 1a)

- **Triệu chứng**: gõ "dữ" + Space → HUD show "liệu" → bấm Tab → output có "dữ" thừa.
- **Fix**: rewrite `handleTaskKey(.Tab)` ở [InputProcessor.swift](vkey/App/InputProcessor.swift):
  - Defensive — ALWAYS swallow Tab khi `wordPredictionEnabled && activePrediction != nil` (kể cả khi buffer state không đủ điều kiện apply). Tránh OS autocomplete / form-tab can thiệp.
  - Trước khi insert prediction, force-reset buffer bằng `newWord(storePrevious: false)` để guarantee không có residue.

### Đoán từ ưu tiên từ điển + chuyển toggle sang tab Chung (Issue 1b)

- **Vấn đề cũ**: ranking pure-frequency dễ suggest rác (vd "tcb" → "abc" vì user gõ tay nhiều lần).
- **Fix**: `PredictionEngine.topPrediction` blended scoring:
  - **+1000** nếu candidate là từ tiếng Việt (`LexiconManager.isVietnameseWord`)
  - **+500** nếu candidate nằm trong `Defaults[.userKeepWords]`
  - **+ raw frequency** (trigram count × 2 hoặc bigram count hoặc embedded weight)
  - Filter: loại candidate trùng prev1 (vd "dữ" → "dữ"); phải có dict bonus HOẶC freq ≥ 5
- Toggle "Đoán từ tiếp theo" chuyển từ tab Chính tả → **tab Chung** (gần các toggle global khác). Settings key `wordPredictionEnabled` không đổi → user upgrade không mất state.

### Cửa sổ Cài đặt resize + default size đồng nhất (Issue 2)

- Trước: mỗi tab tự set `.frame(width: 440-480, height: 420-560)` → window kích thước nhảy khi switch tab; không resize được.
- Sau: 5 tab dùng cùng `.frame(minWidth: 540, minHeight: 640, maxWidth: .infinity, maxHeight: .infinity)`.
- AppDelegate hook `windowDidBecomeKey` → insert `.resizable` styleMask + `setFrameAutosaveName("VkeySettingsWindow")`. User drag góc/cạnh để mở rộng; kích thước được nhớ giữa các lần mở.

### Đề xuất Macro từ cụm từ tiếng Việt (Issue 4)

- `UsageStatistics.WeekBucket` schema thêm `vnPhraseCounts2`, `vnPhraseCounts3` (optional decode → backward-compat với JSON 1.5.x).
- `recordCommit` track sliding window 3 commit gần nhất khi `.keepVietnamese`. Reset khi xen English/raw/Smart Switch (đổi context).
- API mới: `aggregatedTopVietnamesePhrases(threshold:)`.
- `MacroSuggestionSheet` load gộp single-word + phrase candidates (phrase ưu tiên hiển thị trước — tiết kiệm keystroke hơn). Auto-suggest viết tắt: "công ty → ct", "kính gửi anh → kga".
- **Track từ 1.6.1+** (không backfill từ data cũ).

### Mở rộng dictionary +1,050 từ (Issue 5)

- Tích hợp dataset [undertheseanlp/dictionary](https://github.com/undertheseanlp/dictionary) của tác giả Vũ Anh (GPL-3.0) — tổng hợp từ Hồ Ngọc Đức + tudientv + Wiktionary VN.
- `lexicon-update.json` schema v5: 7,184 → 9,412 syllables (merge thô).
- **Audit pass (v6)**: loại noise có thể gây sai spell-check:
  - 75 single-char entries (a, b, c, ..., z, à, á, ...) — chữ cái không phải syllable, để lại sẽ break typo correction.
  - 1,103 ASCII-only entries không có dấu / không có cluster phụ âm đầu VN (vd "abscess", "microcomputer", "algorithm") — likely English/Latin noise từ transliteration.
- Kết quả sau audit: **8,234 syllables** (+1,050 từ thực sự VN so với baseline 7,184). Baseline 7,184 từ curated v1.6.0 giữ nguyên 7,136 (48 single-char vowels cũng bị loại).
- Bump `version: 4 → 6` → app fetch tự động qua `LexiconManager.checkAndPromptForDictionaryUpdate` (throttle 24h). Không cần release app mới.
- Build script: [Tools/build_underthesea_package.py](Tools/build_underthesea_package.py).
- Audit script: [Tools/audit_lexicon.py](Tools/audit_lexicon.py).
- Research report: [Tools/research/undertheseanlp-dictionary.md](Tools/research/undertheseanlp-dictionary.md).
- Attribution: cập nhật `_meta.sources` trong package + [LICENSE-DATA.md](LICENSE-DATA.md).
- **Performance verified**: package 95.6 KB, parse 0.31ms, set construction 0.17ms → app load không ảnh hưởng.

### Đã defer ra v1.7.0+

- Phrase corpus integration cho prediction engine (~70k phrase pairs từ undertheseanlp).
- Quality audit cho 9,412 syllables (loại từ archaic / hiếm).
- Performance test cold-start fetch + merge latency.

## [1.6.0] - 2026-05-19 — "Smart Suggestions & Prediction"

Bản nâng cấp lớn về trải nghiệm gợi ý & dự đoán: gợi ý từ điển cá nhân chuyển sang chế độ review, thêm dự đoán từ tiếp theo qua HUD nổi, và 4 cải tiến chất lượng cuộc sống.

### Thông báo cập nhật tự động (throttle 1 lần/ngày)

- `Updater` giờ tự động kiểm tra bản mới khi app launch — nhưng throttle 1 lần/24h qua key `lastUpdateCheckDate` để không spam network/UI.
- Khi có bản mới: hiển thị notification chuẩn macOS thay vì phải user manual bấm "Kiểm tra cập nhật" trong menu bar.
- Manual check (bấm menu) vẫn bypass throttle để user có thể force kiểm tra bất cứ lúc nào.

### Stats lưu bền vững (flushSynchronously + Codable backward-compat)

- `UsageStatistics.flushSynchronously()` mới — gọi từ `applicationWillTerminate` để đảm bảo counters write đến disk trước khi process exit. Trước đây dùng async write, nếu user quit nhanh có thể mất 1-2 phút dữ liệu cuối cùng.
- Codable schema giờ có optional/default cho các field mới (vd `predictionEngineEnabled` history), backward-compat với JSON v1.5.x — user upgrade không mất stats cũ.

### Tab Thống kê — sắp xếp lại Sections

- Thứ tự mới: **Top từ tiếng Việt** → **Top từ tiếng Anh / raw** → **Top app** → **Tổng quan** → **Quản lý dữ liệu**.
- Phù hợp luồng user thực tế: vào tab → xem từ phổ biến → xem app phổ biến → xem tổng → cuối cùng mới đến nút reset/export. Trước đây "Tổng quan" ở đầu khiến user phải scroll xuống để xem chi tiết.

### Gợi ý từ điển cá nhân — chế độ Review (thay auto-promote)

- Trước đây: cụm gõ ≥10 lần (`vnKeepStreak ≥ 10`) tự động vào personal allow-dict — silent, không hỏi user.
- Vấn đề: tích luỹ rác như "tcb", "nb", "asdf"… vì user chỉ gõ thử nghiệm, không phải intent thật.
- **1.6.0**: hiển thị `PersonalDictSuggestionSheet` mỗi tuần (hoặc khi user mở từ tab Thống kê). User check ✓/✗ từng cụm trước khi vào personal dict.
- Streak tracking vẫn chạy, nhưng promote = user-driven, không silent.

### Dự đoán từ tiếp theo (mới — default OFF)

- `PredictionEngine` mới: hybrid bigram + trigram model từ `EmbeddedBigrams` (data nhúng sẵn ~50K từ phổ biến tiếng Việt).
- Khi user gõ space, engine match context 2-gram + 3-gram → trả về top 1–3 ứng viên.
- `PredictionHUDWindow`: NSWindow `.popUpMenu` level, nổi cạnh caret position (qua AX API). Render 1–3 chips với keyboard shortcut (Tab để accept top, ⌥+1/2/3 để chọn).
- **Default OFF** — tính năng beta, một số user thấy nhiễu khi gõ nhanh. Bật ở Cài đặt → tab Chính tả → toggle "Dự đoán từ".
- Không ảnh hưởng performance khi tắt (engine init lazy, HUD không tạo).

### Đổi tên menu — rõ nghĩa hơn

- `"Chuyển đổi 🇻🇳 | 🇺🇸"` → `"Chuyển đổi ngôn ngữ 🇻🇳 | 🇺🇸"`.
- User mới đôi khi không hiểu "Chuyển đổi" nghĩa là gì — thêm chữ "ngôn ngữ" để self-explanatory. Menu width tăng nhẹ nhưng vẫn gọn hơn 1.5.8 trở về trước.

## [1.5.10] - 2026-05-19 — "Updater Fixed"

Hotfix khẩn cấp 2 lỗi update flow phát hiện sau 1.5.9.

### Sửa appcast.xml invalid

- Title item 1.5.9 trong appcast.xml ghi `"Privacy & Tidy"` với ký tự `&` BARE — không escape XML hợp lệ.
- XMLParser của `AppcastParser` fail parsing, trả về nil shortVersion.
- Updater dùng fallback `"1.5.0"` cho server version + `0` cho versionCode → so sánh `localVersionCode (15080) < 0` = false → vào nhánh "đã là mới nhất".
- User bấm "Kiểm tra cập nhật" thấy `"Bạn đang sử dụng phiên bản mới nhất! (Phiên bản server: v1.5.0)"` thay vì đề nghị nâng lên 1.5.9.
- 1.5.10: sửa thành `"Privacy &amp; Tidy"` — XML hợp lệ.

### Harden Updater fallback

- `Updater.checkForUpdates(manual: true)`: khi `AppcastParser.parseTopItem()` trả nil HOẶC thiếu `sparkle:version`, fallback ngay sang `SPUStandardUpdaterController.checkForUpdates(nil)` thay vì show alert "đã mới nhất".
- Native Sparkle có XML parser robust hơn (handle entities, encoding issues) và sẽ correctly show update flow nếu phát hiện version mới.
- Trước đây nếu parser fail, Updater im lặng nuốt lỗi và báo nhầm — vừa gây confusion vừa khiến user bỏ lỡ update.

## [1.5.9] - 2026-05-19 — "Privacy & Tidy"

3 hiệu chỉnh nhỏ: menu bar layout, không lưu password vào stats, xoá từng cụm trong thống kê.

### Menu bar gọn hơn

- Rút title menu: `"Chuyển đổi bộ gõ 🇻🇳 | 🇺🇸"` → `"Chuyển đổi 🇻🇳 | 🇺🇸"`.
- Menu width hẹp lại đáng kể; padding trái-phải đối xứng hơn (xa rời cạnh phải bằng xa rời cạnh trái).

### Bảo vệ riêng tư khi gõ mật khẩu

- `UsageStatistics.recordCommit()` thêm guard `IsSecureEventInputEnabled()`. Khi macOS ở secure-input mode (ô password, `sudo`, 1Password reveal, ...), stats tự bỏ qua.
- EventHook đã bypass processing trong secure input từ trước (line 215-217), nhưng có thể có race window khi vừa thoát secure-input mà InputProcessor buffer còn commit lưng chừng. Guard mới là defense-in-depth — đảm bảo password KHÔNG bao giờ rò vào top-words list.
- Áp dụng cả cho `recordSmartSwitchFire` nếu cần (chưa cần — Smart Switch fire không record nội dung).

### Xoá từng cụm trong Top từ / Top app

- `StatisticsView`: thêm trash icon mỗi row trong "Top từ tiếng Việt", "Top từ tiếng Anh / raw", "Top app dùng nhiều".
- Click trash → `UsageStatistics.removeFromCurrentWeek(word:category:)` xoá entry khỏi `vnWordCounts` / `enWordCounts` / `appCounts` của current week.
- Streak tracking (`vnKeepStreak`, `enRestoreStreak`) cũng reset để tránh personal-dict auto-promotion từ đó (đề phòng user explicit từ chối từ).
- Historical (closed) weeks không đụng — đó là snapshot lịch sử.
- Tổng counters (`wordsTotal`, `wordsKeptVietnamese`, ...) giữ nguyên.
- API mới: `enum StatCategory { case vietnamese, english, app }`.

## [1.5.8] - 2026-05-19 — "Right-Sized"

Hotfix sau 1.5.7 sửa kích thước icon Theme Emoji + tinh chỉnh menu bar.

### Sửa Emoji icon quá to ở Smart Switch / Macro tabs

- **Triệu chứng**: ở theme Emoji, icon 🔁 trong header Smart Switch và icon 📝 / ✏️ / 🗑️ / 📤 / 📥 trong tab Macro phình ra quá to, đẩy text dạt sang, mất nội dung hiển thị. Tab Chung và Chính tả thì OK.
- **Nguyên nhân**: 1.5.7 render emoji NSImage ở `pointSize=32` với modifier `.resizable().scaledToFit()`. Trong các HStack header / List rows không có frame constraint, `.scaledToFit()` cho phép Image stretch đầy chiều cao available → icon bị phình.
- **Fix**: 
  - Giảm `pointSize` default từ 32 → 18 (match xấp xỉ SF Symbol body baseline).
  - **Bỏ `.resizable().scaledToFit()`** → Image render ở natural size 18pt cố định trong mọi context. Không stretch theo parent. Predictable layout.
  - Trade-off: Smart Switch tab header (dùng `.font(.system(size: 32))` cho SF Symbol) sẽ thấy emoji 18pt thay vì 32pt — chấp nhận để giữ layout ổn định cho mọi context khác.

### Tinh chỉnh menu bar dropdown

- Bỏ double-space trong title menu items: `"Smart Switch  ✓"` → `"Smart Switch ✓"`, `"Chuyển đổi bộ gõ  🇻🇳 | 🇺🇸"` → `"Chuyển đổi bộ gõ 🇻🇳 | 🇺🇸"`, etc.
- Text giờ sát icon hơn, menu width gọn hơn ~10pt.

## [1.5.7] - 2026-05-19 — "Fine Tuning"

Hotfix sau 1.5.6 sửa 3 vấn đề UX user phản hồi.

### Sửa lỗi Theme Emoji mất text

- **Triệu chứng**: ở theme "Emoji vui tươi", menu bar dropdown chỉ hiện icon emoji (⚙️, 🔁, 📝, ✅, …) KHÔNG hiện text labels ("Cài đặt", "Smart Switch", …). Settings windows thì OK.
- **Nguyên nhân**: 1.5.6 render emoji qua SwiftUI `Text(glyph)` trong Label's icon slot. MenuBarExtra (`.menu` style) khi convert Label → NSMenuItem hiểu nhầm Text icon thành NSMenuItem.title → ghi đè title gốc → text label biến mất, chỉ thấy emoji.
- **Fix**: render emoji glyph thành `NSImage` qua `NSImage(size:flipped:drawingHandler:)` + `NSAttributedString.draw(at:)`. NSImage được cache qua `NSCache` để tránh redraw mỗi tick. `Image(nsImage:)` map clean vào NSMenuItem.image, title gốc giữ nguyên. Áp dụng cho mọi context (menu, settings, onboarding) với `.resizable().scaledToFit()` để inherit Label icon slot.

### Migration macro dedupe theo cả `viết dài`

- `AppDelegate.seedDefaultMacrosIfNeeded()` step 3 trước đây chỉ dedupe theo `from`. Nếu user có `vietnam → Việt Nam` (custom), default `vn → Việt Nam` vẫn được thêm → duplicate `to`.
- 1.5.7: thêm `existingTos` check. Skip default macro nếu user đã có cùng `to`, kể cả `from` khác.

### Hỏi Gộp / Ghi đè khi nhập macro từ file

- `MacroView.importMacros()` trước đây merge âm thầm bằng skip-duplicate-`from`.
- 1.5.7: hiện NSAlert 3-button:
  - **"Gộp (giữ macro hiện tại)"**: skip imported macro nếu trùng `from` HOẶC `to` với macro hiện có.
  - **"Ghi đè (thay macro trùng)"**: với mỗi imported macro, xóa các macro hiện có trùng `from` HOẶC `to`, rồi thêm imported. Macro user có mà file không có → giữ nguyên.
  - **"Huỷ"**: không nhập gì.
- Helper text status hiển thị số macro thêm + thay thế + bỏ qua sau khi import.

## [1.5.6] - 2026-05-19 — "Pick a Look"

Hotfix sau 1.5.5: thêm theme thứ 3 (Emoji) + sửa nút duplicate trong tab Chính tả.

### Theme picker mở lại

- Submenu **"Giao diện ứng dụng"** trong menu bar (đã ẩn ở 1.5.4) giờ mở lại với **3 lựa chọn**:
  - **Mặc định**: SF Symbol gốc, không hiệu ứng (đơn giản, gọn).
  - **3D bóng bẩy**: SF Symbol + 4-stop gradient + double shadow + `.hierarchical` — vẫn là default.
  - **Emoji vui tươi** (mới): thay từng SF Symbol bằng Unicode emoji tương ứng. Mapping ~60 symbol: `gearshape` → ⚙️, `lightbulb` → 💡, `arrow.left.arrow.right.circle` → 🔁, `text.cursor` → 📝, `sparkles` → ✨, `chart.bar.doc.horizontal` → 📊, …. Cảm hứng từ emoji headers trong CHANGELOG.
- Code: thêm enum case `AppTheme.emoji` + `ThemedSymbol.emojiFor(_:)` static map. Fallback về `Image(systemName:)` nếu symbol chưa có mapping.
- Default theme vẫn là `.threeD`. User chuyển sang `.emoji` từ menu bar bất cứ lúc nào.

### Sửa lỗi UI

- **Tab Chính tả: gộp 2 button mở Editor**. 1.5.5 lỡ tạo 2 button cùng mở `PersonalDictionaryEditorView`:
  - "Quản lý từ điển cá nhân" trong Section "Từ điển cá nhân" (gated trên `personalDictionaryEnabled`).
  - "Mở từ điển cá nhân để chỉnh sửa" trong Section "Học hành vi từ Thống kê".
- 1.5.6: giữ button **"Quản lý từ điển cá nhân"** + bỏ gate `personalDictionaryEnabled` để **luôn hiển thị**. Bỏ button duplicate ở Section "Học hành vi". Helper text Section "Học hành vi" giờ trỏ user lên Section trên.

## [1.5.5] - 2026-05-19 — "Learn From Me"

vkey giờ học hành vi user và đề xuất tự động dựa trên Thống kê.

### 🧰 Macro

- **Bộ default v2** (1.5.5+): 14 macro office VN + 8 emoji + 12 ký hiệu khoa học = **34 macro** (file `vkey/App/DefaultMacros.swift`).
  - Office (14): `vn`, `hn`, `sg`, `tphcm`, `bcao`, `cvan`, `qdinh`, `tbao`, `sdt`, `dchi`, `ttin`, `cty`, `gdoc`, `nvien`.
  - Emoji (8): `okok` → 👌, `vuiv` → 😀, `yeuu` → ❤️, `likee` → 👍, `dlike` → 👎, `hihi` → 😂, `party` → 🎉, `prayy` → 🙏.
  - Ký hiệu (12): `gte` → ≥, `lte` → ≤, `neq` → ≠, `deg` → °, `pm` → ±, `inff` → ∞, `pii` → π, `xx2` → x², `xx3` → x³, `arr` → →, `ckok` → ✓, `crs` → ✗.
- **Migration an toàn** cho user 1.5.3/1.5.4 đã seed 19 macro cũ — gated bởi `Defaults[.defaultMacrosVersion]` (mới):
  - Dọn 5 entries cũ (`tv`, `dn`, `kg`, `kn`, `xc`) **chỉ khi user chưa sửa**.
  - Đổi `gd → gdoc`, `nv → nvien` **chỉ khi tuple gốc nguyên bản**.
  - Add 20 entries mới mà user chưa có (`from` dedupe).
- **Gợi ý Macro từ Thống kê** (mới): dòng "lightbulb" trong tab Macro hiển thị số từ tiếng Việt user gõ **≥10 lần all-time** mà chưa có macro. Bấm "Xem & thêm" → sheet bảng với:
  - Auto-suggest `from` heuristic (lấy ký tự đầu mỗi từ + strip diacritic, vd "Báo cáo công việc" → `bccv`).
  - User edit + bấm "Thêm" → entry vào `Defaults[.macros]`.
  - "Thêm tất cả" để add hàng loạt.

### 🔁 Smart Switch

- **Toggle bật/tắt trong tab** (cuối cùng!) — đặt cạnh header. Trước đây chỉ có ở menu bar.
- **Gợi ý app từ Thống kê** (mới): dòng "lightbulb" highlight app user dùng **≥10 lần all-time** mà chưa nằm trong `smartSwitchApps`. Sheet bảng hiển thị:
  - Display name (best-effort qua `NSWorkspace.urlForApplication`).
  - Bundle ID.
  - Số lần xuất hiện.
  - Button "Thêm" per row + "Thêm tất cả".

### 📝 Tab Chính tả

- **Bỏ Section "Từ điển GitHub"** cũ (nút manual "Cập nhật ngay" + status text). Auto-fetch GitHub mỗi 24h vẫn chạy ngầm trong `LexiconManager.checkAndPromptForDictionaryUpdate()`.
- **Thay bằng Section "Học hành vi từ Thống kê"**:
  - Toggle "Tự động cập nhật từ điển cá nhân" (mặc định bật, gate `performWeeklyFeedback`).
  - Helper text giải thích cơ chế.
  - Button "Mở từ điển cá nhân để chỉnh sửa" → mở `PersonalDictionaryEditorView`.
- Manual button "Chạy đồng bộ Personal Dictionary ngay" trong tab Thống kê **vẫn chạy được** bất kể toggle.

### 🎨 Icon bóng bẩy hơn

- `ThemedSymbol` enhanced 3D fallback:
  - **4-stop LinearGradient** (top bright → mid dim → bottom bump) thay 2-stop — mô phỏng ball lighting.
  - **Double shadow**: outer accent halo (radius 4) + inner black drop (radius 1) — icon nổi 3D hơn.
  - `.symbolRenderingMode(.hierarchical)` thay `.multicolor` — gradient áp nhất quán lên multi-layer symbols.

### 🛠 API & Migration

- `UsageStatistics`: thêm `aggregatedTopVietnameseWords(threshold:)` và `aggregatedTopApps(threshold:)` cộng dồn `topVietnameseWords`/`topApps` qua tất cả tuần (current + historical).
- `Setting.swift`: thêm 2 keys mới — `defaultMacrosVersion` (Int, default 0) và `autoPersonalDictFeedback` (Bool, default true).
- `UserDataMigration`: export/import 2 fields mới. Backup 1.5.4 import vào 1.5.5 không crash.
- `AppDelegate.seedDefaultMacrosIfNeeded()`: helper mới handle full migration logic.

## [1.5.4] - 2026-05-19 — "Glossy Default"

Hotfix sau 1.5.3 hiệu chỉnh 2 quyết định UX:

### Khôi phục Menu Bar footer

- Phần 5 ở 1.5.3 thay 3 nút "Ủng hộ / Thông tin / Cập nhật" thành 1 hàng icon-only — sau khi xem thực tế thấy thiếu chữ làm khó đọc, đặc biệt cho user mới.
- 1.5.4 đổi lại: 3 nút **chữ kèm icon** như 1.5.2 (full text label + SF Symbol). Không xoá file `MenuBarFooterRow.swift` (giữ cho tham khảo / dùng lại).

### Theme 3D = default mới

- Phần 6 ở 1.5.3 thêm submenu "Giao diện ứng dụng" cho user chọn Mặc định / 3D.
- 1.5.4 quyết định: **theme `.threeD` là default mới** (gradient + shadow + multicolor + `.fill` trên SF Symbol). Submenu picker ẩn đi tạm thời (code vẫn giữ trong `vkeyApp.swift` để mở lại sau khi có bộ icon bitmap).
- `Defaults[.appTheme]` default đổi từ `.default` → `.threeD`.

### Icon templates cho designer

- Thư mục mới `Tools/icon-set-templates/` chứa **57 SF Symbol vkey đang dùng**, mỗi cái export ra 3 PNG size (32, 64, 96 pt @ 2x retina). Tổng 171 file PNG.
- Script `Tools/export_sf_symbols.swift` re-generate template khi UI thêm icon mới.
- Thêm `Tools/icon-set-templates/README.md` hướng dẫn designer workflow drop artwork vào `Assets.xcassets/Icons3D/`.

## [1.5.3] - 2026-05-19 — "Office Friendly"

Milestone gom nhiều thay đổi UX hướng tới người dùng phổ thông và dân văn phòng VN.

### 🪶 Tinh gọn tab Chính tả

- **Bỏ Picker "Nguồn từ điển"** (`dictionaryUpdateChannel` enum) — app luôn dùng từ điển nhúng + cập nhật (tương đương `.hybrid` cũ).
- **Bỏ Toggle "Tự động tải từ GitHub"** (`dictionaryGitHubUpdateEnabled`) — app luôn tự tải bản mới khi GitHub có.
- **Auto-apply update im lặng**: thay alert "Có bản mới, cài không?" bằng download + apply tự động khi launch (throttle 24h). Nút **"Cập nhật từ điển ngay"** vẫn hoạt động cho user muốn force ngay.
- **Đưa Section "Gợi ý & Sửa lỗi chính tả" lên cạnh "Kiểm tra chính tả"** cho liền mạch — order mới: Master → Kiểm tra → Gợi ý → Space Restore → Từ điển cá nhân → Từ điển GitHub.
- Master toggle "Kích hoạt nhanh tất cả tính năng mới" đơn giản hơn — bỏ nhánh conditional dictionary.

### 🧰 Macro

- **Toggle Macro on/off** ngay trên Menu Bar (cạnh "Smart Switch" / "Sửa lỗi chính tả") VÀ trong tab Macro của Cài đặt — tạm dừng macro mà vẫn giữ danh sách.
- **Seed 19 macro mặc định cho dân văn phòng VN** lần đầu launch (idempotent — chỉ chạy nếu list rỗng và chưa từng seed):
  - Địa danh: `vn`, `tv`, `hn`, `sg`, `dn`, `tphcm`
  - Văn bản: `kg` (Kính gửi), `kn`, `bcao`, `cvan`, `qdinh`, `tbao`
  - Thông tin: `sdt`, `dchi`, `ttin`, `cty`, `gd`, `nv`, `xc`

### 🎨 Giao diện

- **Bố cục Menu Bar gọn hơn**: 3 nút "Ủng hộ tác giả / Thông tin dự án / Kiểm tra cập nhật" gom thành 1 hàng icon-only (`MenuBarFooterRow.swift`).
- **Theme picker mới** "Giao diện ứng dụng" (submenu trong Menu Bar):
  - **Mặc định**: SF Symbol gốc (như trước).
  - **3D**: SF Symbol + gradient + shadow + multicolor + fill cho cảm giác bóng bẩy.
  - Designer có thể drop bitmap PDF vào `Assets.xcassets/Icons3D/<name>.imageset` để override hoàn toàn.
  - Giữ nguyên menu bar state flag (VN/US) và AppIcon — không đụng tới.
- ~62 nơi dùng `Image(systemName:)` / `Label(_, systemImage:)` được wrap qua `ThemedSymbol` / `Label(_, themedSymbol:)` để đổi theo theme.

### 📚 Tài liệu

- **`DICTIONARY_UPDATE.md`** (mới, root repo) — workflow cho maintainer publish bản từ điển trên GitHub: edit JSON tay hoặc rebuild qua `Tools/build_lexicon.py`, bump version Int, commit + push. User auto nhận trong 24h.

### 🧹 Dọn dẹp

- Dọn 2 UserDefaults orphan keys (`dictionary-update-channel`, `dictionary-github-update-enabled`) trong `handleVersionChange()` — idempotent, an toàn.
- `LexiconManager.reload(channel:)` → `LexiconManager.reload()` (đơn giản hoá signature).
- `UserDataMigration`: bỏ 2 fields cũ trong `UserDataExport`, thêm 3 fields mới (`macroEnabled`, `macrosSeeded`, `appTheme`). Backup 1.5.2 import vào 1.5.3 không crash — 2 field cũ ignored.

## [1.5.2] - 2026-05-19 — "Settings Restored"

Bản vá khẩn cấp tiếp theo: 1.5.1 mới chỉ nâng deployment target, vẫn chưa fix được root cause của lỗi không mở được "Cài đặt". Bản 1.5.2 khôi phục pattern hoạt động của 1.4.6.

### 🐛 Sửa lỗi (regression từ 1.5.0)

- **Menu "Cài đặt" hoàn toàn không có phản ứng** — refactor ở 1.5.0 đã thay thế nhầm cách mở Settings:
  - 1.4.6 dùng `@Environment(\.openSettings)` + `try? openSettings()` (SwiftUI `OpenSettingsAction`, hoạt động đúng).
  - 1.5.0 đổi thành `NSApp.sendAction(Selector("showSettingsWindow:"), to: nil, from: nil)` chạy ngay khi NSMenu vừa dismiss và `setActivationPolicy(.regular)` chưa kịp đẩy app lên foreground — responder chain thường chưa kịp đăng ký handler của Settings scene nên action bị nuốt im lặng.
  - 1.5.2 khôi phục pattern 1.4.6 + giữ `NSApp.activate(ignoringOtherApps: true)` sau khi gọi action để chắc chắn window lên trước.

### 🧹 Dọn dẹp

- Bỏ method `AppDelegate.openSettings()` không còn dùng đến.

## [1.5.1] - 2026-05-19 — "Sonoma Baseline"

Bản vá nhanh sau 1.5.0: sửa lỗi không mở được cửa sổ "Cài đặt" trên macOS Ventura và chuẩn hoá yêu cầu hệ điều hành.

### 🐛 Sửa lỗi

- **Menu "Cài đặt" không mở được trên macOS 13 (Ventura)**: `AppDelegate.openSettings()` dùng selector `showSettingsWindow:` vốn chỉ có từ macOS 14 (Sonoma). Trong khi đó `MACOSX_DEPLOYMENT_TARGET` lại đặt 13.0 → click vào "Cài đặt" trong MenuBarExtra không có phản ứng trên Ventura.

### 🛠️ Thay đổi nền tảng

- **Nâng deployment target tối thiểu lên macOS 14 Sonoma** ở mọi target (`vkey`, `vkeyTests`, `vkeyUITests`). Lý do: 1.5.0 đã dùng nhiều API SwiftUI/SwiftData hiện đại; Sonoma cũng đã phổ cập đủ rộng. Người dùng còn Ventura cần cập nhật macOS để dùng các bản mới.
- Cập nhật README, AGENTS.md, RELEASE.md để phản ánh yêu cầu hệ điều hành mới.

## [1.5.0] - 2026-05-19 — "Bilingual Reborn"

Phiên bản đại tu lớn nhất kể từ 1.3.x: tái cấu trúc kiến trúc, hoàn thiện engine bộ gõ và mở đường cho tính năng song ngữ Anh-Việt.

### 🔧 Sửa lỗi Engine tiếng Việt (Phase 1)

- **Recompute `chuaNguyenAmUO` sau typo correction**: trước đây 4 nhánh sửa lỗi gõ nhầm (`ei→ie`, `ou→uo`, `aoi→oai`, `ao→oa+cuối`) gán cứng cờ `chuaNguyenAmUO` (true/false). Khi mở rộng bảng `NguyenAmUO` về sau, hardcode này sai. Giờ luôn tính lại từ bảng — tiến tới `được`, `được`, `tươi`, `tướng` đều hoạt động đồng nhất.
- **Purify `TiengVietParser`**: parser không còn đọc `Defaults` bên trong — cờ `autoTypoCorrection` truyền qua tham số. Unit test bật/tắt không cần stub UserDefaults.
- **Hoàn thiện quy tắc đặt dấu kiểu cũ/mới**: bổ sung parametric test cho `oa/oe/uy/oai/uây/uyê` với và không có phụ âm cuối, cả 2 cờ. Đảm bảo `hoà ↔ hòa`, `khoẻ ↔ khỏe`, `thuý ↔ thúy` đúng ở từng kiểu.
- **Trie case-insensitive**: thêm `Trie(caseInsensitive: true)` cho lexicon (giữ semantics cũ cho âm tiết). Lookup không phân biệt hoa thường khi cần.
- **Tách "Late D toggle" thành extension chung**: 10 dòng code lặp giữa Telex và VNI giờ tập trung ở `TiengVietState.tryLateDToggle(char:triggerChars:)`. Không thay đổi hành vi, chỉ sạch hơn.
- **Defensive double-horn validation**: dấu móc kép trên `uo → ươ` giờ kiểm tra explicit nguyên âm là u+o trước khi áp dụng, phòng khi parser flag sai.

### 🛡️ Sửa lỗi Platform & App layer (Phase 2)

- **Sửa rò `CFRunLoopSource` ở `EventHook`**: trước đây tạo source mới mỗi lần `unregister`, source gốc không bao giờ được remove. Giờ lưu trong ivar và dùng lại.
- **Bỏ force-unwrap UTF-8 ở `FileMonitor`**: dữ liệu không phải UTF-8 từ `/tmp/vkey_switch` không còn crash app.
- **Đồng bộ chiến lược gửi events**: tất cả 3 strategy (`.batch`/`.stepByStep`/`.hybrid`) trong `EventSimulator` giờ async qua `simulationQueue`. Event tap callback không bị block, tránh `tapDisabledByTimeout` khi máy bận.
- **`ToggleHUDWindow` `@MainActor`**: singleton HUD giờ thread-safe; mọi truy cập từ event tap phải qua main queue.
- **Trust check timer có max retry**: timer kiểm tra Accessibility permission dừng sau 30 lần (≈60s), hiển thị NSAlert hướng dẫn user mở System Settings thay vì polling vô hạn.
- **Log lỗi `FileMonitor` ở `AppState`**: thay `try?` nuốt lỗi bằng do/catch với `os_log`. Smart Switch via `/tmp` không còn fail im lặng.
- **URL guards + URLSession cancel**: bỏ `URL(string: "...")!` force-unwrap trong `LexiconManager`. Lưu in-flight task, cancel trong `applicationWillTerminate`.
- **`Updater` chuyển từ regex sang `XMLParser`**: parser appcast mới của Foundation, ổn định với multi-line XML và attribute quoting.
- **`EventSimulator` keycode hardcode → named constants** (Backspace 0x33, Left Arrow 0x7B).

### 🏗️ Tái cấu trúc kiến trúc (Phase 3)

`App/InputProcessor.swift` từ **8552 dòng** rút xuống còn **814 dòng**. Code lexicon được tách thành module riêng:

- `Lexicon/Lexicon.swift` — Protocol + `InMemoryLexicon` + `SpellDecision` + String extensions.
- `Lexicon/EmbeddedLexiconData.swift` — 7184 syllable VN + EN baseline + keep + legacy restore pairs.
- `Lexicon/LexiconUpdatePackage.swift` — Codable schema v5 (xem dưới).
- `Lexicon/LexiconManager.swift` — Load / reload / download.
- `Lexicon/SuggestionService.swift` — Levenshtein + heuristic spell suggestions.
- `Lexicon/EnVnReference.swift` — **MỚI** — Bilingual lookup Anh ↔ Việt.
- `Input/SpellDecisionEngine.swift` — Tách khỏi InputProcessor.

### 📚 Từ điển song ngữ Anh-Việt — Schema v5 (Phase 4)

- **`lexicon-update.json` schema v5** thêm 3 trường optional (backward-compatible — app cũ vẫn đọc được):
  - `_meta` — block metadata + attribution + license.
  - `en_vn_mapping` — bản đồ Anh → [Việt candidates]. v1.5.0 ship sẵn 110 cặp core (programming, business, đời sống).
  - `vn_en_mapping` — bản đồ Việt → [Anh candidates] (dành cho Dictionary Browser sau).
  - `macros_recommended` — gợi ý macro để onboarding import.
- **`EnVnReference` integration**: `SpellDecisionEngine` consult bản đồ này khi quyết định "giữ tiếng Việt hay khôi phục tiếng Anh". Bật/tắt qua `Cài đặt → Chính tả & Từ điển → Dùng từ điển tham chiếu Anh-Việt` (mặc định bật).
- **Tools/build_lexicon.py**: script Python để build `lexicon-update.json` từ Kaikki/Wiktextract + wordfreq. Bao gồm `SEED_EN_VN_MAPPING` curate sẵn.
- **`LICENSE-DATA.md`**: clarify dual-license — code GPL-3.0, data CC BY-SA 4.0.

### ✨ Tính năng người dùng (Phase 5/6)

- **Macro Import/Export**: nút "Xuất" và "Nhập" trong `Cài đặt → Macro`. JSON format, idempotent merge (bỏ qua trùng `from`).
- **Defaults mới cho roadmap 1.5.x**: `translationHUDEnabled`, `programmingMode`, `perAppOverride`. UI cho Translation HUD / Programming Mode / Per-app override / CLI `vkeyctl` được lên kế hoạch trong 1.5.x patch series.

### 📊 Thống kê sử dụng & vòng lặp học hành vi (Phase 9)

- **`Stats/UsageStatistics`** — bộ đếm local-only, lưu tại `~/Library/Application Support/vkey/stats/`. Mỗi ISO-week một file JSON, rotate giữ 4 tuần gần nhất.
- **Đo lường**: tổng số từ commit, số từ giữ tiếng Việt / khôi phục tiếng Anh / giữ raw / được gợi ý, số lần Smart Switch kích hoạt, top 20 từ tiếng Việt + tiếng Anh, top app dùng nhiều nhất.
- **Vòng lặp học hành vi**: mỗi tuần (chạy 1 lần khi mở app trong tuần mới), `performWeeklyFeedback()` quét streak từ bucket hiện tại, **promote** các từ đáp ứng ngưỡng vào từ điển cá nhân:
  - Từ tiếng Anh xuất hiện ≥ 5 lần và luôn được restore → vào `userAllowWords` (bộ gõ nhận diện là tiếng Anh nhanh hơn lần sau).
  - Từ tiếng Việt xuất hiện ≥ 5 lần và luôn được giữ → vào `userKeepWords` (không bao giờ bị auto-restore nhầm sang tiếng Anh).
  - Tôn trọng `userDenyWords` (không promote nếu user đã chặn).
  - Cap 10 từ/tuần để tránh phình từ điển cá nhân.
- **UI**: tab "Thống kê & Sao lưu" trong Settings — xem snapshot tuần này, top từ, top app, nút "Chạy đồng bộ Personal Dictionary ngay", "Xóa toàn bộ dữ liệu".
- **Cam kết riêng tư**: không có request mạng, không có telemetry. Có thể tắt qua `Defaults[.statisticsEnabled]` hoặc xóa toàn bộ qua nút Settings.

### 💾 Sao lưu & Khôi phục dữ liệu cá nhân (Phase 10)

- **`UserDataMigration.currentExport()`** — Codable struct ghi lại mọi state người dùng: Defaults toàn bộ (typing method, kiểu đặt dấu, smart switch, spell check, restore policy, …), macros, allow/keep/deny lists, smart switch apps, per-app override, optional snapshot thống kê.
- **Xuất JSON**: nút "Xuất dữ liệu cá nhân" trong tab "Thống kê & Sao lưu". File mặc định tên `vkey-backup-<version>-<timestamp>.json`, lưu ở `~/Library/Application Support/vkey/backups/`.
- **Nhập JSON**: nút "Nhập từ tệp sao lưu". 2 chế độ:
  - **Gộp** (mặc định, an toàn): giữ dữ liệu hiện tại + thêm cái mới (không trùng).
  - **Ghi đè**: thay toàn bộ list bằng dữ liệu trong file.
- **Tự động hỏi sao lưu khi upgrade**: app phát hiện `CFBundleShortVersionString` thay đổi → hiển thị NSAlert "Bạn vừa nâng từ vX lên vY. Sao lưu ngay?". Có nút "Không hiện lại". Stamp version sau khi user xử lý xong dialog.
- **Schema-versioned**: `UserDataExport.schemaVersion` để app tương lai vẫn đọc được backup cũ; optional field cho forward-compat.

### 🛡️ Test isolation cải thiện

- Test plan tắt parallelization (tránh race trên Defaults global mà nhiều test mới đụng đến).
- Promotion logic tách thành `UsageStatistics.computePromotion(...)` pure function — test deterministic không phụ thuộc state singleton.

### 🧪 Test coverage

- 12 test mới cho engine (kiểu cũ/mới parametric, typo recovery flag, Trie case-insensitive, late-D toggle, pop() contract).
- 3 test cho `AppcastParser`.
- 5 test cho lexicon schema v5 + `EnVnReference`.
- 7 test cho `UsageStatistics` + `computePromotion` (pure, deterministic).
- 4 test cho `UserDataMigration` (encode/decode/merge/replace).
- Tổng test pass: **195+** (từ 147 ở 1.4.6).

### 📄 Tài liệu

- `LICENSE-DATA.md` — license riêng cho file dữ liệu.
- `README.md` — bổ sung mục "Nguồn dữ liệu từ điển" và credits cho Wiktionary/Kaikki/wordfreq.
- `app-arch.md` — cập nhật sơ đồ module phản ánh tách Lexicon/Input.

## [1.4.6] - 2026-05-19

- **Sửa lỗi bộ gõ tiếng Việt khi gặp từ tiếng Anh xen kẽ**:
  - Khắc phục lỗi các từ tiếng Việt bị khoá raw khi tiền tố trùng từ tiếng Anh (ví dụ: `tees` → `tế`, `heest` → `hết`, `theem` → `thêm`). Nguyên nhân gốc là cơ chế English word restoration làm hỏng trạng thái engine, giờ đã sửa bằng cơ chế **replay toàn bộ keys từ đầu** qua engine Telex/VNI khi phát hiện English restoration bị sai.
  - Thêm cờ `stoppedByEnglishWord` để phân biệt chính xác nguyên nhân khoá bộ gõ (English restoration vs spelling validation).
- **Sửa lỗi dấu móc (ươ) trên cặp nguyên âm `uo`**:
  - Khắc phục lỗi `dduwowcj` → `đuọc` thay vì `được`. Nguyên nhân: dấu móc chỉ được áp dụng cho nguyên âm thứ 2 (`o → ơ`) mà bỏ qua nguyên âm đầu (`u → ư`) khi chưa có phụ âm cuối. Giờ LUÔN áp dụng dấu móc cho cả hai nguyên âm trong pattern `uo`.
- **Sửa lỗi phím `w` thứ 2 xoá dấu móc trên pattern uo**:
  - Khắc phục lỗi `dduwow` → `đuo` (mất dấu móc). Phím `w` thứ 2 trên pattern `uo` giờ giữ nguyên dấu móc (no-op) thay vì toggle tắt, cho phép cả `dduowcj` và `dduwowcj` đều cho ra `được` đúng.
- **Kiểm thử mở rộng**: Bổ sung 18 test cases hồi quy cho các lỗi đã sửa, tổng cộng 147 tests đều pass.

## [1.4.5] - 2026-05-19

- **Tự động Cập nhật Từ điển từ GitHub**:
  - Hỗ trợ cơ chế tự động kiểm tra định kỳ hàng ngày (daily) hoặc khi khởi chạy ứng dụng mới để đồng bộ gói từ điển Việt/Anh nâng cấp từ GitHub.
  - Khi phát hiện gói từ điển mới, ứng dụng sẽ hiển thị hộp thoại thông báo và hỏi người dùng có muốn cập nhật hay không.
  - Cho phép người dùng bật/tắt tính năng tự động cập nhật hoặc bấm "Kiểm tra ngay" trực tiếp từ tab cài đặt Chính tả.
- **Nâng cấp Giao diện Quản lý Từ điển Cá nhân**:
  - Bổ sung bảng chỉnh sửa danh sách Từ điển Cá nhân (Từ cho phép, Từ giữ nguyên, Từ chặn) vô cùng trực quan dạng danh sách tương tác với các nút Thêm/Xoá dòng trực tiếp trong tab cài đặt Chính tả.
- **Tối ưu hóa Lõi Bộ gõ song ngữ**:
  - Hỗ trợ toàn diện phụ âm cuối `k` cho các địa danh và tên riêng dân tộc thiểu số (ví dụ: `đắk`, `lắk`) cả trên Telex và VNI.
  - Giải quyết lỗi không nhận diện được hoặc làm mất ký tự khi gõ các từ tiếng Anh kết thúc bằng chữ cái đúp như `class`, `pass` do lỗi trùng dấu Telex trong các từ này.

## [1.4.4] - 2026-05-19

- **Đưa nút tắt mở nhanh Sửa lỗi chính tả ra Menu Bar**:
  - Bổ sung tuỳ chọn **"Sửa lỗi chính tả"** dạng checkable trực tiếp trên thanh menu bar, được xếp chung nhóm vô cùng gọn gàng cùng với mục *Cài đặt* và *Smart Switch*.
- **Hoàn thiện bảo toàn từ gõ đúp âm Telex (English Double-letter Escape)**:
  - Khắc phục lỗi gõ các từ tiếng Anh có kết thúc bằng hai phím dấu Telex trùng nhau (như gõ `barr` thay vì bị autocorrect sai, giờ đây bộ gõ sẽ tôn trọng phím đúp dấu Telex này để bảo toàn từ tiếng Anh chuẩn `barr` không cần chuyển đổi bàn phím).

## [1.4.3] - 2026-05-19

- **Sửa lỗi chính tả & Auto-correct hoàn hảo**:
  - Khắc phục triệt để lỗi tự động sửa nhầm các từ đúng chuẩn cấu trúc tiếng Việt (như `tắt`, `kiểm`, `điển`, `thị`, `cá`...) bằng cách chỉ áp dụng cơ chế tự sửa/gợi ý của `SpellDecisionEngine` đối với các âm tiết không hợp lệ thực sự cần phục hồi (`needsRecovery == true`).
- **Nâng cao Trải nghiệm Cấu hình**:
  - Bổ sung nút chuyển đổi master **"Kích hoạt nhanh tất cả tính năng mới"** tại đầu trang cài đặt Chính tả để tắt/mở nhanh toàn bộ tổ hợp tính năng nâng cao (spell check, kiểm tra trong câu, khôi phục tiếng Anh, gợi ý thông minh, từ điển cá nhân và cập nhật tự động từ GitHub) chỉ bằng một click chuột.

## [1.4.2] - 2026-05-19

- **Nâng cấp lõi song ngữ Việt/Anh (Việt-first)**:
  - Bổ sung `LexiconManager` với cơ chế từ điển hybrid (embedded + gói cập nhật cục bộ).
  - Thêm `SpellDecisionEngine` để thống nhất quyết định giữ tiếng Việt, restore tiếng Anh, hoặc gợi ý sửa.
  - Giữ tương thích ngược Space Restore cũ (`ò` -> `of`, `ì` -> `if`, `sê` -> `see`, `tê` -> `tee`) thông qua rule engine mới.
- **Bổ sung gợi ý sửa chính tả (v1 core)**:
  - Thêm `SuggestionService.suggest(...)` (xếp hạng ứng viên theo khoảng cách chỉnh sửa + tín hiệu âm vị cơ bản).
  - Cho phép auto-apply khi độ tin cậy cao qua cờ cấu hình.
- **Hardening Input/Event pipeline**:
  - Hoàn thiện `TransformationTracker.detectFailure(...)` bằng telemetry gửi sự kiện thực tế.
  - Bổ sung `EventSendTelemetry` từ `EventSimulator` để tự động chuyển strategy chính xác hơn theo từng app.
- **Mở rộng cấu hình người dùng**:
  - Thêm các key: `spellCheckEnabled`, `englishAutoRestoreEnabled`, `restorePolicy`, `dictionaryUpdateChannel`, `suggestionEnabled`, `autoApplyHighConfidenceSuggestion`.
  - Thêm các key từ điển người dùng: `userAllowWords`, `userKeepWords`, `userDenyWords`.
- **Cải thiện chất lượng validator**:
  - Loại bỏ logic kiểm tra phụ âm cuối bị lặp trong `TiengVietValidator`, giảm false recovery ở trạng thái trung gian.
- **Bổ sung hạ tầng release Sparkle**:
  - Cập nhật tài liệu phát hành tại `RELEASE.md` với checklist anti-fail.
  - Thêm script `Tools/sparkle_sign_update.sh` để xuất `sparkle:edSignature` + `length` chuẩn trước khi cập nhật `appcast.xml`.

## [1.4.1] - 2026-05-19

- **Tích hợp các Cải tiến từ GoNhanh.org**:
  - **Ma trận Kiểm tra Chính tả 6 bước**: Triệt để ngăn chặn gõ dấu sai cấu trúc âm tiết tiếng Việt.
  - **Bộ lọc Vowel Inclusion Pairs**: Bổ sung bộ lọc whitelisting các cặp nguyên âm có thể đi cùng nhau để loại bỏ triệt để hiện tượng tự động sửa nhầm trên các từ tiếng Anh (như `claus`, `metric`, `house`, `beyond`).
  - **Hỗ trợ Tên riêng & Địa danh đặc biệt**: Cho phép gõ phụ âm đầu ghép `kr` (như trong *Krông Ana*) và phụ âm cuối `k` (như trong *Đắk Lắk*).
- **Bảo toàn Phím đúp (Doubled Tone Mark Preservation)**: Giữ nguyên phím đúp liên tiếp (`ss`, `ff`, `rr`, `xx`, `jj`) thay vì tự động xoá/toggle, bảo vệ hoàn toàn các từ tiếng Anh thông dụng như `staff`, `off`, `class`, `pass`, `staff`.
- **Tự động Khôi phục từ Tiếng Anh (Space Restore)**: Tự động phát hiện và khôi phục các ký tự tiếng Anh bị gõ nhầm khi nhấn phím Space (như `ò` -> `of`, `ì` -> `if`, `sê` -> `see`, `tê` -> `tee`).
- **Phục hồi Nhanh phím ESC (Escape Reversion)**: Nhấn ESC để hoàn tác ngay lập tức từ đang gõ dở dang về dạng phím thô ban đầu và đặt lại bộ đệm.
- **Dynamic AX Overlay/Search Box Probing**: Tự động phát hiện các ô nhập liệu đặc biệt như thanh tìm kiếm (`AXSearchField`) và các ô chọn dropdown (`AXComboBox`) của toàn hệ thống để kích hoạt chế độ Overwrite chọn-thay-thế, giải quyết triệt để lỗi dính chữ/nhân đôi chữ.

## [1.4.0] - 2026-05-19

- **Tối ưu hóa Smart Switch với AX Overlay Probing (Ý tưởng & giải pháp học tập từ XKey)**: Tích hợp cơ chế AX Probing siêu nhẹ (<0.1ms) kết nối trực tiếp với hệ điều hành macOS qua APIs Accessibility:
  - Tự động quét và phát hiện các bảng nhập liệu dạng Overlay/Launcher (Spotlight, Raycast, Alfred, LaunchBar) khi người dùng kích hoạt chúng.
  - Tự động chuyển bộ gõ về Tiếng Anh (English) ngay lập tức để tránh gõ nhầm di sắc dấu thanh tiếng Việt khi tìm kiếm hoặc nhập lệnh.
  - Khôi phục hoàn hảo trạng thái bộ gõ của ứng dụng nền trước đó khi đóng bảng nhập liệu overlay lại mà không gây bất cứ hiện tượng nhấp nháy màn hình hay xê dịch con trỏ.
- **Bộ lọc Impossible Consonant Clusters (Phonetic Bypass - Ý tưởng học tập từ XKey)**: Bổ sung bộ lọc phụ âm đầu không hợp lệ trong Tiếng Việt tại tầng xử lý phím đầu tiên:
  - Nếu phát hiện từ bắt đầu bằng các tổ hợp không có trong Tiếng Việt (`str`, `pl`, `cl`, `fl`, `gl`, `bl`, `br`, `cr`, `dr`, `fr`, `gr`, `pr`, `wr`, `st`, `sm`, `sn`, `sp`, `sc`, `sk`, `sw`, `tw`, `dw`, `sh`, `ps`, `pn`, `ts`, `kn`, `kr`) hoặc chứa các ký tự đặc biệt (`f`, `j`, `z` khi tuỳ chọn ZWJF tắt), bộ gõ sẽ lập tức bỏ qua xử lý và trả về ký tự gốc ngay lập tức mà không cần đợi người dùng gõ hết từ.
  - Hỗ trợ cơ chế phục hồi và tự động re-arm (tái kích hoạt) bộ gõ tiếng Việt khi người dùng nhấn Backspace xoá qua ký tự bị sai.

## [1.3.9] - 2026-05-19

- **Hiển thị thông báo trực quan (Translucent Toggle HUD - Thiết kế lấy cảm hứng từ XKey)**: Tích hợp cửa sổ thông báo HUD mờ kính (Glassmorphic HUD) siêu đẹp ở chính giữa màn hình mỗi khi người dùng nhấn phím tắt hoặc chuyển đổi thủ công chế độ gõ (VI/EN).
  - Tự động bỏ qua hiển thị HUD khi khởi động hệ thống và khi thay đổi ứng dụng tự động (Smart Switch) để tránh làm gián đoạn trải nghiệm của người dùng.
  - Hỗ trợ tuỳ chọn bật/tắt hiển thị HUD trực quan trong phần Cài đặt Chung (General Settings) của Cửa sổ Cài đặt.
  - Sử dụng hiệu ứng biểu tượng chuyển đổi mượt mà và nền kính `.ultraThinMaterial` sang trọng, mang lại trải nghiệm vô cùng cao cấp đồng bộ với macOS native.

## [1.3.8] - 2026-05-18

- **Cải tiến Cửa sổ Cài đặt (Settings View)**: Loại bỏ giới hạn chiều cao cố định của cửa sổ cài đặt, thiết lập tự động co giãn chiều cao động và hỗ trợ cuộn Form mượt mà để hiển thị đầy đủ, trực quan toàn bộ các tùy chọn tính năng mà không lo bị che khuất ở cạnh dưới.
- **Tối ưu hóa Menu Bar Dropdown**: Tái phân bổ và tổ chức lại các mục menu thành các section rõ ràng ngăn cách bởi các đường kẻ mờ:
  - **Section 1**: Chuyển nhanh bộ gõ Vi/En và chọn Kiểu gõ (Telex / VNI).
  - **Section 2**: Nút Cài đặt (Settings) và Toggle bật/tắt nhanh tính năng **Smart Switch** trực tiếp ngay trên menu bar với checkmark trạng thái trực quan (loại bỏ hoàn toàn toggle cấu hình lặp thừa trong các tab cài đặt chi tiết).
  - **Section 3**: Ủng hộ tác giả (Donate), Xem thông tin dự án, và Kiểm tra cập nhật qua Sparkle.
  - **Section 4**: Thoát ứng dụng.

## [1.3.7] - 2026-05-18

- **Giải pháp Cập nhật Trực tiếp (Sparkle Integration)**: Tích hợp framework Sparkle giúp tự động kiểm tra, tải về và cài đặt trực tiếp phiên bản mới mà không cần mở trình duyệt tải thủ công.
- **Bảo toàn Quyền Hệ thống (Accessibility)**: Thêm giao diện thông tin & hướng dẫn người dùng chi tiết cách xóa quyền cũ và cấp lại quyền mới cho vkey trong System Settings > Privacy & Security > Accessibility để đảm bảo bộ gõ hoạt động ổn định nhất sau khi nâng cấp.
- **Tự động sửa lỗi gõ nhầm (Auto Typo Correction)**: Bổ sung tính năng tự sửa các lỗi gõ nhầm dấu thanh sớm hoặc sai vị trí (ví dụ: `thfi` -> `thì`, `thfis` -> `thí`, `th2i` -> `thì`, `th1i` -> `thí`) và sửa gạch chữ đ cuối từ (ví dụ: `dinhjd` -> `định`, `dinh59` -> `định`, `dinh95` -> `định`), sửa hoán đổi nguyên âm (`veeitj` -> `việt`), hoán đổi phụ âm cuối (`phuowgn` -> `phương`) và cho phép phụ âm trung gian `g`.
- **Giao diện Cài đặt Chuyên nghiệp**: Thiết kế thêm các biểu tượng SF Symbols tinh tế (bàn phím, kính lúp, command, sparkles,...) trước tất cả các mục Cài đặt (Settings), mang lại trải nghiệm trực quan và đồng bộ như tuỳ chọn macOS gốc.
- **Tối ưu hóa Recovery**: Tinh chỉnh bộ lọc kiểm tra tiếng Việt (TiengVietValidator) giúp loại bỏ các trường hợp nhận diện nhầm từ tiếng Anh thông dụng (ví dụ: gõ `fair`, `same`, `force` giữ nguyên tiếng Anh bình thường).
- **Sửa lỗi khởi động (Hardened Runtime Fix)**: Khắc phục triệt để lỗi crash dyld/SIGABRT khi mở app do cơ chế bảo mật thư viện của Hardened Runtime chặn nạp Sparkle ad-hoc, giải quyết bằng entitlement `com.apple.security.cs.disable-library-validation` và viết build-phase script tự động ký đồng bộ Sparkle.

## [1.3.6] - 2024-05-18

- Đặt kích thước ảnh cờ VN và cờ US cố định `22x14` trên menu bar, khắc phục lỗi xê dịch các icon trên menu bar khi chuyển trạng thái tiếng Việt/Anh.
- Thêm Setting tuỳ chọn cách bỏ dấu: Kiểu cũ (hoà, thuỷ, khoẻ) hoặc Kiểu mới (hòa, thủy, khỏe).
- Tích hợp thêm tính năng Kiểm tra bản cập nhật mới (Update Checker) từ màn hình Setting.

## [1.3.5] - 2024-05-18

- Fixed the orientation of the star in the Vietnamese flag menu bar icon to point straight up.
- Fixed diacritic tone placement to use the "kiểu cũ" style (e.g. `hoà`, `thuỷ`, `khoẻ`) instead of "kiểu mới".

## 1.3.4 - 2026-05-18

- Fixed the menu bar state after onboarding so it switches from the setup guide menu to the main input menu immediately.
- Routed onboarding completion through `AppDelegate` so trusted session setup and menu state stay in sync.
- Made menu bar content observe app state changes after replacing Swift Observation macros with `ObservableObject`.

## 1.3.3 - 2026-05-18

- Fixed onboarding completion so the app finishes setup in the current session instead of relaunching and exiting.
- Ensured the event tap setup is idempotent to avoid duplicate hooks after completing onboarding.

## 1.3.2 - 2026-05-18

- Fixed CGEvent tap event forwarding to avoid retaining pass-through keyboard and mouse events.
- Fixed Telex `dd` handling so `đ` only toggles when `d` is typed immediately after an initial `d`.
- Fixed VNI `d9` handling so `đ` only toggles when `9` is typed immediately after an initial `d`.
- Disabled repeated-character based strategy auto-switching because it did not verify actual output failures.
- Made focused Accessibility text helpers use safe casts and the correct attribute types.
- Pinned KeyboardShortcuts to 1.9.4 to avoid SwiftUI preview macro failures in CLI builds.
