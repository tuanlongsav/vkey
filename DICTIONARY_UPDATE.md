# Cập nhật từ điển vkey

Tài liệu cho maintainer: cách publish bản từ điển mới mà KHÔNG cần phát hành app DMG mới. Người dùng app từ 1.5.3+ sẽ tự nhận update trong 24h kế tiếp sau khi launch (im lặng, không cần action).

## Tổng quan cơ chế

- Người dùng cài vkey 1.5.x trở lên kèm bản từ điển nhúng (embedded) ở `EmbeddedLexiconData.swift`.
- Khi launch, app tự gọi `LexiconManager.checkAndPromptForDictionaryUpdate()` — request HTTP GET tới GitHub.
- **Endpoint từ v1.6.2+**: `https://raw.githubusercontent.com/tuanlongsav/vkey/main/lexicon-update.json` (CDN, không giới hạn 1 MB, không bị rate-limit anonymous, cache 300s).
- **Endpoint v1.5.x → v1.6.1 (legacy)**: `https://api.github.com/repos/tuanlongsav/vkey/contents/lexicon-update.json` với header `Accept: application/vnd.github.v3.raw`. Có giới hạn 1 MB raw + rate-limit 60 req/h.
- Throttle 24h client-side qua `Defaults[.lastDictionaryCheckDate]` để tránh spam GitHub.
- Nếu `package.version > currentVersion` (so sánh Int trực tiếp): tự download + ghi vào `~/Library/Application Support/vkey/lexicon/lexicon-update.json` + reload lexicon — KHÔNG hỏi user, KHÔNG hiển thị alert.
- `checkAndPromptForDictionaryUpdate(force:)` có tham số `force` để bỏ qua throttle, nhưng **không UI nào gọi nó** — hiện chỉ `AppDelegate` gọi lúc launch với `force: false`.

## Quy trình maintainer

### 1. Cài Python deps (lần đầu)

```bash
pip3 install wordfreq requests
```

### 2. Cập nhật từ điển

**Option A — Chỉ thêm vài entry** (sửa JSON tay, nhanh nhất):

1. Mở file `lexicon-update.json` ở **root repo** — đây là file duy nhất app fetch.
2. Thêm/sửa entry vào section tương ứng:
   - `vietnamese[]` — danh sách âm tiết tiếng Việt hợp lệ.
   - `english[]` — top từ tiếng Anh được nhận diện cho Space Restore.
   - `keep[]` — từ tiếng Việt luôn giữ nguyên, không auto-restore.
3. **Bump `"version"` lên +1** (hiện tại 11 → 12). Bắt buộc, nếu không user sẽ không nhận update.
4. Verify JSON hợp lệ:
   ```bash
   jq . lexicon-update.json > /dev/null && echo OK
   ```

**Option B — Rebuild toàn bộ** (refresh wordfreq + Wiktionary):

```bash
python3 Tools/build_lexicon.py \
  --out lexicon-update.json \
  --kaikki-download
```

Script tự bump `version` = version cũ + 1 và mang `_meta.cleanup` sang. Trước đây nó ghi cứng `"version": 5`, chạy lên file version cao hơn là **hạ version → mọi client ngừng nhận cập nhật**; nếu bạn có bản script cũ hơn thì đừng dùng.

**Option C — Chỉ làm mới `en_vn_mapping`** (không đụng `vietnamese[]` / `english[]`):

```bash
python3 Tools/merge_en_vn_mapping.py \
  --kaikki ~/.cache/vkey/raw-wiktextract-data.jsonl.gz \
  --in lexicon-update.json --out lexicon-update.json

python3 Tools/merge_en_vn_mapping.py --verify lexicon-update.json
```

Cần `pip install wordfreq` và dump Kaikki (~2,6 GB, tải một lần từ
<https://kaikki.org/dictionary/raw-wiktextract-data.jsonl.gz>).

> ⚠️ `en_vn_mapping` không phải dữ liệu tra cứu thuần. `SpellDecisionEngine` coi **mọi key trong đó là từ tiếng Anh**, nên thêm entry là nới rộng phạm vi Space Restore. Script đã loại những key trùng cách gõ tiếng Việt (`cas` = `cá`) — đừng thêm entry bằng tay mà bỏ qua bộ lọc đó.

> Lưu ý: chỉ có MỘT file từ điển trong repo — `lexicon-update.json` ở **root**. Bản `lexicon/lexicon-update.json` (staging/backup) đã bị xoá vì trôi khỏi bản chính (kẹt ở version 9, thừa 32 entry rác dạng `chưởì`, `ngườì`) và không đường code nào đọc nó.

### 3. Commit + push

```bash
git add lexicon-update.json
git commit -m "Lexicon vN: <mô tả thay đổi ngắn>"
git push origin main
```

Không cần push lên branch khác — endpoint của app gọi tới `main` mặc định.

### 4. Verify endpoint

Sau push 30s–1 phút (GitHub propagation), kiểm tra version trả về đúng:

```bash
# v1.6.2+ endpoint (CDN, recommended)
curl -s https://raw.githubusercontent.com/tuanlongsav/vkey/main/lexicon-update.json | jq .version

# Legacy v1.5.x → v1.6.1 endpoint (vẫn hoạt động, fallback)
curl -s -H "Accept: application/vnd.github.v3.raw" \
  https://api.github.com/repos/tuanlongsav/vkey/contents/lexicon-update.json | jq .version
```

Output phải là số version mới bạn vừa bump.

### 5. Người dùng nhận update khi nào?

- **Tự động**: lần launch tiếp theo của app sau >24h từ lần check trước (`Defaults[.lastDictionaryCheckDate]`).
- **Không có nút force trong UI.** Muốn thử ngay trên máy mình thì xoá key throttle rồi mở lại app:
  `defaults delete dev.longht.vkey last-dictionary-check-date`
- Update apply im lặng — KHÔNG có alert. Lexicon mới có hiệu lực ngay sau khi `reload()` chạy xong (thường <500ms).

## Quy ước version

- **Chỉ tăng**. Không reset, không downgrade.
- **Bump kể cả khi chỉ sửa 1 từ** — app dùng comparison đơn giản `Int >` để biết cần download.
- **Độc lập với version app** (app đang ở `4.22`, từ điển ở `11`). Dictionary version chỉ là Int trong JSON.
- Nếu bạn lỡ commit version cũ trùng/lùi, push commit khác bump version mới — không gãy gì.

## Rate limit & cache

- **v1.6.2+ endpoint (`raw.githubusercontent.com`)**: KHÔNG rate-limit anonymous, KHÔNG giới hạn 1 MB, CDN cache 300s. Không lo chạm limit kể cả khi user share NAT.
- **Legacy endpoint (`api.github.com/.../contents`)**: 60 req/giờ/IP cho anonymous, raw bị giới hạn 1 MB.
- App dùng `cachePolicy = .reloadIgnoringLocalCacheData` để bypass URLCache local. Không bị cache stale.
- **Local cache** trên máy user: `~/Library/Application Support/vkey/lexicon/lexicon-update.json`. App tự ghi đè khi có version mới hơn.

## Audit tools (v1.6.1+)

Khi merge data từ nguồn ngoài (vd undertheseanlp/dictionary), DÙNG các script trong `Tools/`:

| Script | Mục đích |
|--------|---------|
| [`Tools/lexicon_common.py`](Tools/lexicon_common.py) | Luật và I/O dùng chung: bộ lọc va chạm Telex, ghi file atomic, dedup `_meta.sources`, các giới hạn phản chiếu `validated()` phía Swift. Không chạy trực tiếp |
| [`Tools/merge_en_vn_mapping.py`](Tools/merge_en_vn_mapping.py) | Thêm `en_vn_mapping` (English → tiếng Việt) từ dump Kaikki. Chỉ ghi đúng một trường, giữ nguyên phần còn lại của gói |
| [`Tools/build_underthesea_package.py`](Tools/build_underthesea_package.py) | Merge thô single-token từ undertheseanlp JSONL vào lexicon-update.json |
| [`Tools/build_autocorrect_dict.py`](Tools/build_autocorrect_dict.py) | Dựng từ điển tự sửa nhúng (`vkey/Resources/autocorrect-syllables.tsv` tần suất wordfreq 'vi', `autocorrect-phrases.txt` từ ghép 2–3 âm tiết của undertheseanlp). Chạy lại khi đổi `syllables.txt` hoặc tập `vietnamese[]` của gói |
| [`Tools/audit_lexicon.py`](Tools/audit_lexicon.py) | Loại noise — single-char + ASCII-only no-VN-marker entries (chống false-positive English) |
| [`Tools/merge_underthesea_deep.py`](Tools/merge_underthesea_deep.py) | Deep merge từ multi-word phrases với 3-tier classification (A cross-validated, B single-phrase + phonotactic, C ASCII loanword whitelist) |

Workflow:
```bash
git clone --depth 1 https://github.com/undertheseanlp/dictionary.git /tmp/undertheseanlp-dictionary
python3 Tools/merge_underthesea_deep.py \
  --underthesea /tmp/undertheseanlp-dictionary/dictionary/words.txt \
  --in lexicon-update.json --out lexicon-update.json
# Sau khi merge, optional cleanup:
python3 Tools/audit_lexicon.py
```

### Bảng cặp âm tiết kề nhau (`autocorrect-bigrams.bin`)

[`Tools/count_bigrams.py`](Tools/count_bigrams.py) đếm cặp âm tiết liền nhau trên Wikipedia tiếng Việt (đã lọc bot,
như `count_phrase_freq.py` / `mine_collocations.py`) và ghi `vkey/Resources/autocorrect-bigrams.bin` (định dạng
trong docstring của script). Index từ vựng lấy từ `autocorrect-syllables.tsv`, nên **phải chạy lại mỗi khi tệp đó
đổi** (và sau khi chạy lại hai script trên nếu chúng đổi từ vựng). Tất định; mặc định tự chọn `minCount` nhỏ nhất ≥ 2
sao cho tệp ≤ 1,5 MB (`--min-count`, `--max-bytes` để ghi đè):

```bash
python3 -m venv /tmp/vkey-venv && /tmp/vkey-venv/bin/pip install pyarrow
/tmp/vkey-venv/bin/python -I Tools/count_bigrams.py \
  --parquet-dir /Volumes/DATA/Claude/_du-lieu/wikipedia-vi-20231101
```

### Bất biến: key `en_vn_mapping` không được trùng cách gõ Telex

Mọi key trong `en_vn_mapping` được `SpellDecisionEngine` coi là **từ tiếng Anh**
([SpellDecisionEngine.swift](Packages/VKeyCore/Sources/VKeyCore/Input/SpellDecisionEngine.swift), nhánh
`lookupEnglish`). Nên một key vô tình trùng chuỗi phím Telex của một âm tiết
tiếng Việt sẽ khiến Space Restore khôi phục về phím thô **ngay lúc người dùng
vừa gõ xong một từ tiếng Việt** — `mow` là cách gõ "mơ", `coo` là "cô", `hoof`
là "hồ". Hiện chỉ lộ ra với chính sách khôi phục "Ưu tiên EN" ("Ưu tiên VI" và
"Cân bằng" giữ chữ có dấu), nhưng bất biến này giữ cho mọi chính sách.

`lexicon_common.collides_with_vietnamese` chặn ba lớp: dạng không dấu, phím dấu
cuối (`sfrxj`), và chuỗi phím đầy đủ kể cả phím biến nguyên âm (`w`, `aa`, `ee`,
`oo`, `dd`). Mọi script ghi vào trường này đều phải đi qua nó.

Kiểm và vá:

```bash
python3 Tools/merge_en_vn_mapping.py --verify lexicon-update.json
```

Nếu báo có key trùng — thường là do bộ lọc vừa siết lại, còn dữ liệu thì đã ship
từ trước — vá tại chỗ mà không cần tải lại dump 2,5 GB:

```bash
python3 Tools/merge_en_vn_mapping.py --prune-collisions lexicon-update.json --dry-run
```

Bỏ `--dry-run` để ghi thật (tự bump `version` và ghi vào `_meta.cleanup`).

## Schema (tham khảo)

Nguồn chuẩn của schema là `vkey/Lexicon/LexiconUpdatePackage.swift` (Codable struct) — mục này chỉ tóm tắt.

**Bắt buộc**: `version`, `vietnamese`, `english`, `keep`.
**Tuỳ chọn** (thiếu vẫn decode được — `JSONDecoder` bỏ qua key lạ, nên schema forward/backward compatible): `en_vn_mapping`, `vn_en_mapping`, `macros_recommended`, `_meta`, `sig`.

File hiện tại (version 11) có 4 trường bắt buộc + `en_vn_mapping` + `_meta`. `vn_en_mapping` và `macros_recommended` vẫn bỏ trống — giữ trong schema để bật lại mà không phải đổi code.

```json
{
  "version": 11,
  "en_vn_mapping": { "abbreviation": ["viết tắt", "bài tóm tắt"] },
  "vietnamese": ["a", "à", "á", "ả", "..."],
  "english": ["the", "of", "and", "..."],
  "keep": ["lisa", "maria", "para", "sara"],
  "_meta": {
    "version": 1,
    "generated_at": "2026-05-19T15:27:57.368371+00:00",
    "license_of_aggregate": "GPL-3.0",
    "sources": [{ "name": "...", "url": "...", "license": "...", "used_for": "..." }],
    "cleanup": [{ "at": "...", "rule": "...", "before": 0, "after": 0, "baseline_ref": "..." }]
  }
}
```

Hai điều dễ hiểu nhầm:

- `_meta.version` (= 1) là version của **khối metadata**, KHÔNG phải version gói từ điển. Cái app so sánh để quyết định tải là `version` ở top-level.
- `_meta.cleanup` do `Tools/audit_lexicon.py` ghi thêm; nó không nằm trong Codable struct nên app bỏ qua, chỉ dùng để truy vết đợt làm sạch.

Trường `sig` (Ed25519, base64) dành cho ký gói server-side — xem `LexiconSignatureVerifier`. Hiện **chưa bật**: `LexiconManager.lexiconPublicKeyBase64` rỗng nên verify luôn trả true.

## Troubleshooting

- **Push xong nhưng user không thấy update?** Check `Defaults[.lastDictionaryCheckDate]` — nếu vừa check trong 24h thì phải đợi hết 24h; không có nút force trong UI.
- **JSON parse fail trên app?** Verify lại bằng `jq`. Lỗi decode → app silent skip + giữ embedded data.
- **Endpoint trả 404?** Verify file tồn tại đúng vị trí trên branch `main`: `lexicon-update.json` (root repo). Path trong code: `repos/tuanlongsav/vkey/contents/lexicon-update.json` — KHÔNG có prefix `vkey/lexicon/`.
