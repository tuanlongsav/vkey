# Research — đối chiếu bộ gõ khác và thuật toán tự sửa (12/2026)

> **Ảnh chụp ngày 2026-12-10 — giữ nguyên làm hồ sơ, KHÔNG cập nhật.** Ghi lại điều
> các bộ gõ khác làm, để chọn việc cho vkey. Mỗi ý kèm nguồn đã mở được; ý chưa
> kiểm chứng gom ở cuối. Số liệu là của chính dự án đó tự báo, chưa đo lại.

## 1. Bộ gõ tiếng Việt

### Cách đưa chữ ra ứng dụng

| Bộ gõ | Cách làm | Nguồn |
|---|---|---|
| OpenKey | Nguồn event `Private`, gửi bằng `CGEventTapPostEvent(proxy)` ngay trong callback (đồng bộ), tối đa 16 UniChar mỗi event. Phá autocomplete bằng ký tự rỗng U+202F (U+200C cho Sublime) rồi thêm một backspace; Chromium dùng Shift+← thay ký tự rỗng. | [OpenKey.mm](https://raw.githubusercontent.com/tuyenvm/OpenKey/master/Sources/OpenKey/macOS/ModernKey/OpenKey.mm) |
| OpenKey PR #333 (fork, chưa gộp) | Tạo CGEvent backspace MỚI mỗi lần (event tái dùng làm lệch timestamp ở Apple Mail); watchdog 500 ms gọi `CGEventTapIsEnabled`; bỏ mouse-drag khỏi mask. | [PR #333](https://github.com/tuyenvm/OpenKey/pull/333) |
| XKey | Sáu cách gửi (`slow`, `fast`, `selection`, `autocomplete`, `axDirect`, `passthrough`), độ trễ ba thành phần (backspace, chờ, chữ) theo app; terminal 8/25/8 ms, Google Docs 5/10/8 ms. Semaphore chống backspace đến trước lần chèn trước. Phím thường không gọi AX. | [AppBehaviorDetector.swift](https://raw.githubusercontent.com/xmannv/xkey/main/Shared/AppBehaviorDetector.swift), [CharacterInjector.swift](https://raw.githubusercontent.com/xmannv/xkey/main/XKey/EventHandling/CharacterInjector.swift), [AdvancedInjectionMethods.swift](https://raw.githubusercontent.com/xmannv/xkey/main/XKey/EventHandling/AdvancedInjectionMethods.swift) |
| GoNhanh | N backspace, chờ 0,8 ms, một event Unicode; ô tìm kiếm / thanh địa chỉ / Office / JetBrains dùng Selection, chọn theo AX role. Engine Rust, ước tổng < 1 ms mỗi phím. | [system-architecture.md](https://raw.githubusercontent.com/khaphanspace/gonhanh.org/main/docs/system-architecture.md) |
| PHTV | Hàm quyết định thuần (`PHTVInputStrategyService`); tap trên luồng riêng; mọi AX qua một cổng; ghi lỗi độ dài NFC/NFD lệch giữa đếm và gửi. | [PHTVInputStrategyService.swift](https://raw.githubusercontent.com/PhamHungTien/PHTV/main/Apps/macOS/PHTV/Input/PHTVInputStrategyService.swift), [TEXT_OUTPUT_AUDIT.md](https://raw.githubusercontent.com/PhamHungTien/PHTV/main/docs/TEXT_OUTPUT_AUDIT.md), [ARCHITECTURE.md](https://raw.githubusercontent.com/PhamHungTien/PHTV/main/docs/ARCHITECTURE.md) |
| ibus-bamboo | Preedit gạch chân (mặc định) + 5 chế độ không gạch chân, nhớ theo app. | [ibus-bamboo](https://github.com/BambooEngine/ibus-bamboo) |
| vnkey | Lõi Rust qua C FFI; macOS dùng IMKit. | [vnkey](https://github.com/marixdev/vnkey) |

vkey đã có tương đương: bất biến "dạng phát == dạng đếm" (v4.15), `.axDirect` cho
omnibox/Spotlight, nguồn event dùng chung (rò 16 KB/lần đã đo ở `Tools/probe`),
watchdog tap, Secure Input theo app giữ, đứng ngoài remote desktop.

### Lớp lỗi hay gặp trong issue tracker

- Autocomplete thanh địa chỉ đúp chữ: OpenKey #37, GoNhanh #21, XKey #72, PHTV #72.
- Spotlight dính chữ: OpenKey #315, XKey #112 #286, EVKey #57.
- Terminal / CLI nhảy, mất chữ: XKey #28, GoNhanh #364, PHTV #109 #121.
- Khôi phục tiếng Anh sai: PHTV #57 (`đi`, `đo`), #165 (`Engineer`), #90; XKey #60 #92 #98; GoNhanh #26.
- Bàn phím không phải US: PHTV #35 (QWERTZ).
- Xung đột Text Replacement của macOS / Typinator: PHTV #52 #146, EVKey #35.
- Không bộ gõ nào học thói quen người dùng ngoài từ điển cá nhân.

## 2. IME khác và thuật toán

| Nguồn | Ý cốt lõi | Dùng cho vkey |
|---|---|---|
| librime `NearSearchCorrector` | BFS trên phím thô đi cùng trie, phím kề +1, cắt nhánh khi hết tiền tố; tối đa 4 ứng viên sửa, sửa bị phạt dưới khớp đúng. [corrector.cc](https://github.com/rime/librime/blob/master/src/rime/dict/corrector.cc), [script_translator.cc](https://github.com/rime/librime/blob/master/src/rime/gear/script_translator.cc) | Hạn mức cứng: vkey đã có (`maxInsertKeyKeys`, `maxDeepTierKeys`). |
| librime poet | Beam 7 trạng thái, điểm câu = điểm cha + grammar(ngữ cảnh 1 từ). [poet.cc](https://raw.githubusercontent.com/rime/librime/master/src/rime/gear/poet.cc) | Ngữ cảnh cặp từ có trọng số → bigram. |
| Mozc | Từ được sửa bị cộng phạt 3000 vào word cost; lịch sử người dùng đánh dấu `removed` khi xoá. [key_corrector.cc](https://code.googlesource.com/mozc/+/HEAD/src/converter/key_corrector.cc), [user_history_predictor.cc](https://github.com/google/mozc/blob/master/src/prediction/user_history_predictor.cc) | vkey đã có "Chữ không tự sửa" sau hai lần hoàn tác. |
| fcitx5 libime | Trộn lịch sử trong log: `max(s, log10((1−w)·10^s + w·10^u))` — thói quen chỉ nâng, không hạ; bigram lịch sử 3 bể giảm dần. Biến thể phím kề sinh sẵn. [userlanguagemodel.cpp](https://github.com/fcitx/libime/blob/master/src/libime/core/userlanguagemodel.cpp), [historybigram.cpp](https://github.com/fcitx/libime/blob/master/src/libime/core/historybigram.cpp) | Thói quen của vkey đã chỉ cộng (`personalPhraseCap`). |
| LatinIME (bản FUTO) | Chi phí theo loại lỗi: phím kề 0,07 ≪ thay bất kỳ 0,38 < bỏ 0,47 < đảo 0,56 < thừa 0,72; ngưỡng tự sửa trên điểm chuẩn hoá. [scoring_params.cpp](https://raw.githubusercontent.com/futo-org/android-keyboard/master/native/jni/src/suggest/policyimpl/typing/scoring_params.cpp) | Thứ tự chi phí khớp `TypoCorrector.editWeight`. |
| Gboard (Ouyang et al. 2017) | Giải mã FST: spatial model + LM n-gram; tự sửa theo margin giữa ứng viên và chữ gõ ra; phạt thêm khi sửa khỏi chữ đã hợp lệ ("far" → "fat"). [arXiv 1704.03987](https://arxiv.org/abs/1704.03987) | vkey không sửa chữ có thật (trừ thói quen); LM → bigram. |
| Brill & Moore 2000 | Error model theo chuỗi con α→β có vị trí; cửa sổ 2–3 ký tự là đủ. [P00-1037](https://aclanthology.org/P00-1037/) | Cần log gõ thật — chưa có. |
| Stupid Backoff (Brants et al. 2007) | Tần suất tương đối, lùi về bậc thấp nhân 0,4, không chuẩn hoá. [D07-1090](https://aclanthology.org/D07-1090/) | Chọn cho bigram của vkey: rẻ, không cần làm trơn. |
| KenLM | PROBING (băm) nhanh, TRIE có lượng tử hoá nhỏ. [kenlm.pdf](https://kheafield.com/papers/avenue/kenlm.pdf) | Ý lượng tử hoá: 1 byte log2 count. |
| SymSpell | Symmetric delete, tra gần đúng nhanh. [SymSpell](https://github.com/wolfgarbe/SymSpell) | Không cần: vkey sửa ở không gian phím, 2,4 ms/từ hỏng. |
| VSEC (Do et al. 2021) | Bộ lỗi chính tả tiếng Việt thật 9.341 câu; mô hình transformer. [VSEC](https://github.com/VSEC2021/VSEC), [arXiv 2111.00640](https://arxiv.org/pdf/2111.00640) | Không có chuỗi phím thô; vkey đo trên câu UD-VTB tự tiêm lỗi. |

## 3. Quyết định cho vkey

- **Làm (giai đoạn 1):** bảng cặp âm tiết kề nhau đếm trên Wikipedia (Stupid Backoff,
  lượng tử 1 byte), bộ đo trên câu thật UD-VTB, ca thử lỗi engine từ issue bộ gõ khác.
- **Đo trước rồi mới làm (giai đoạn 2):** thứ tự phím khi gửi bất đồng bộ (T2 trong
  `Tools/probe/README.md`); tạo CGEvent backspace mới mỗi lần.
- **Đo trước rồi mới làm (giai đoạn 3):** thời gian callback và số message AX mỗi phím.
- **Không làm:** transformer/BART, FST đầy đủ, Kneser–Ney bậc cao, Levenshtein
  automaton, BK-tree, IMKit/preedit, luật theo tiêu đề cửa sổ (đã gỡ có chủ ý).

## 4. Chưa kiểm chứng

- Mã nguồn EVKey (repo chỉ có bản phát hành); ukengine, fcitx5-unikey, fcitx5-bamboo, goxkey, NAKL chưa mở.
- Mozc lattice / connection cost / `GetScore()`; librime `formula_d`; công thức forgetting curve và chặn sửa lại sau hoàn tác của LatinIME bản AOSP gốc.
- Bản sửa trong phần lớn issue chỉ có lời maintainer, không có commit để đối chiếu.
- Số độ trễ của GoNhanh và hằng số trong bảng XKey (chỉ đọc 100 KB đầu tệp 157 KB).
