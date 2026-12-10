# Data License (vkey lexicon files)

> **TL;DR**: vkey's *source code* is **GPL-3.0**; the *dictionary data* in
> [`lexicon-update.json`](lexicon-update.json) is **CC BY-SA 4.0**. They're licensed separately
> because the data is partly derived from Wiktionary (CC BY-SA 4.0), which
> isn't redistributable under GPL alone. Both licences are share-alike —
> downstream forks must keep the same terms and credit the upstream sources.

---

## Why dual licensing?

Starting in **v1.5.0** vkey ships a bilingual reference dictionary
(`lexicon-update.json`, schema v5) that includes:

- **Vietnamese syllable list (8,793 entries, lexicon v13)** — hợp nhất từ hai nguồn:
  - [@hieuthi / common-vietnamese-syllables](https://github.com/vietnameselanguage/syllable) (~7,184 syllables phổ biến, baseline curated từ v1.5.0).
  - [@undertheseanlp / dictionary](https://github.com/undertheseanlp/dictionary) (syllables bổ sung, tổng hợp từ Hồ Ngọc Đức + tudientv + Wiktionary VN), tác giả Vũ Anh, license **GPL-3.0** — ghi công đầy đủ nguồn gốc bên cạnh phần dữ liệu Wiktionary/Wikipedia **CC BY-SA 4.0**.
  - **44 single-char Vietnamese diacritics** (`à`, `á`, `ạ`, `ả`, `ã`, `ý`, `ô`, `ở`, `ề`, `ệ`...) — giữ các nguyên âm đơn có dấu dùng được trong tiếng Việt, loại ASCII đơn và 22 ký tự mức sàn không dùng độc lập (`ă`, `â`, `ấ`, `ỵ`…).
  - Mỗi entry được rà soát qua **phonotactic, tone-placement & Unicode filter** (loại lỗi ngữ âm/vị trí dấu thanh bất khả thi như `đuờng`/`hìinh`/`côống`/`gịa`/`ngươí`/`tươì`, ký tự ngoài bảng chữ cái Việt như `lŏàn`, lỗi OCR rõ rệt như `aỏi`/`biêt`/`lâp`/`têt`, và từ tiếng Anh / ASCII ngoại lai lọt gói) và **3-tier classification** (cross-validated A / single-phrase B / ASCII loanword C). Audit scripts: [Tools/audit_lexicon.py](Tools/audit_lexicon.py), [Tools/merge_underthesea_deep.py](Tools/merge_underthesea_deep.py).
- **English word list (10,948 entries, cũng nhúng dự phòng offline tại `vkey/Resources/english-common.txt`)** — kết hợp chọn lọc từ:
  - [wordfreq](https://github.com/rspeer/wordfreq) (mã Apache-2.0/MIT, dữ liệu **CC BY-SA 4.0**),
  - [SCOWL](https://github.com/en-wl/wordlist) (size ≤ 60 + `data/hacker`, Kevin Atkinson — giấy phép **Permissive MIT/BSD-compatible**),
  - [Open English WordNet (OEWN)](https://github.com/globalwordnet/english-wordnet) (**CC BY 4.0**).
  Build script: [Tools/clean_english_lexicon.py](Tools/clean_english_lexicon.py).

- **English → Vietnamese mapping (3,019 entries, `en_vn_mapping`, rời rạc hoàn toàn với `english[]`)** —
  extracted from English Wiktionary via
  [Wiktextract](https://github.com/tatuylonen/wiktextract) +
  [Kaikki.org](https://kaikki.org/dictionary/rawdata.html), distributed
  under **CC BY-SA 4.0** by the Wikimedia community. First shipped in
  lexicon v11; every earlier package (v3 … v10) carried the field empty.
  Build script: [Tools/merge_en_vn_mapping.py](Tools/merge_en_vn_mapping.py).

The reverse map `vn_en_mapping` is reserved in the schema but not shipped.

- **Từ điển tự sửa (autocorrect, nhúng trong app, từ 5.2)** — hai tệp trong
  `vkey/Resources/`, chỉ dùng để xếp hạng ứng viên khi tự sửa và phân đoạn cụm có nghĩa:
  - `autocorrect-syllables.tsv` (8.799 âm tiết) — tần suất âm tiết (Zipf × 100) kết hợp
    [wordfreq](https://github.com/rspeer/wordfreq) ('vi') và [Wikipedia tiếng Việt](https://vi.wikipedia.org/)
    đã lọc bài bot stub + gộp biến thể dấu cũ/mới.
  - `autocorrect-phrases.txt` (77.534 cụm sau khử trùng khoá chuẩn dấu cũ/mới): hợp nhất từ
    [@undertheseanlp / dictionary](https://github.com/undertheseanlp/dictionary) (GPL-3.0, Vũ Anh),
    **Wiktionary tiếng Việt & tiếng Anh** qua [Kaikki.org](https://kaikki.org/dictionary/Vietnamese/index.html)
    (**CC BY-SA 4.0**, lọc POS chuẩn, +5.283 cụm hiện đại như "an ninh mạng", "an toàn dữ liệu",
    "nước mặt"), và [UD_Vietnamese-VTB](https://github.com/UniversalDependencies/UD_Vietnamese-VTB)
    (**CC BY-SA**, +87 từ ghép chuẩn vàng); gắn tần suất (Zipf × 100) trên
    [Wikipedia tiếng Việt](https://vi.wikipedia.org/) (`wikimedia/wikipedia` `20231101.vi`, CC BY-SA 4.0,
    đã lọc 698k bài stub bot). Bổ sung collocation 2–3 âm tiết chọn bằng **NPMI + LLR ($G^2$)
    + Left/Right Branching Entropy + Accessor Variety + C-value + lọc biên hư từ** (0 dòng trùng biến thể dấu cũ/mới).
  - `autocorrect-bigrams.bin`: số đếm cặp âm tiết kề nhau trên [Wikipedia tiếng Việt](https://vi.wikipedia.org/)
    (`wikimedia/wikipedia` `20231101.vi`, CC BY-SA 4.0, đã lọc bài stub bot); chỉ nhúng số đếm tổng hợp,
    không chép văn bản. Dựng bằng [Tools/count_bigrams.py](Tools/count_bigrams.py).
  Build script: [Tools/build_autocorrect_dict.py](Tools/build_autocorrect_dict.py),
  tần suất cụm & âm tiết: [Tools/count_phrase_freq.py](Tools/count_phrase_freq.py),
  khai phá collocation: [Tools/mine_collocations.py](Tools/mine_collocations.py),
  tiện ích lọc bot/hư từ: [Tools/wiki_common.py](Tools/wiki_common.py).

GPL-3.0 cannot relicense CC BY-SA 4.0 data — the two licences are
incompatible for joint redistribution **as a single artifact**. The
accepted practice for open-source projects in this situation is to license
each kind of artifact separately. That's what we do here.

---

## License terms

| Path | License |
|---|---|
| All Swift / Objective-C / Python source code (`vkey/`, `Tools/`, `vkeyTests/`, `vkeyUITests/`) | **GNU General Public License v3.0** ([LICENSE](LICENSE)) |
| Dictionary data (`lexicon-update.json`, `vkey/Resources/autocorrect-*`, `vkey/Resources/english-common.txt`, plus any future lexicon `*.json` files) | **Creative Commons Attribution-ShareAlike 4.0 International** (CC BY-SA 4.0) — <https://creativecommons.org/licenses/by-sa/4.0/> |
| App assets / icons / screenshots in `images/` | Same as source (GPL-3.0) unless noted otherwise inside the file |

The build script that assembles the dictionary
([`Tools/build_lexicon.py`](Tools/build_lexicon.py)) is GPL-3.0; the **output
JSON file** it produces is CC BY-SA 4.0.

---

## What you must do when you fork or redistribute

If you fork vkey and want to ship the lexicon:

1. Keep `LICENSE-DATA.md` (this file) in the repo.
2. Keep the `_meta.sources` block at the top of `lexicon-update.json` intact
   — it carries upstream attribution and license info.
3. Provide attribution in your README pointing back to:
   - vkey ([@tuanlongsav](https://github.com/tuanlongsav/vkey))
   - Vietnamese & English Wiktionary via Wiktextract / Kaikki.org (CC BY-SA 4.0)
   - common-vietnamese-syllables by [@hieuthi](https://github.com/vietnameselanguage/syllable)
   - dictionary by [@undertheseanlp](https://github.com/undertheseanlp/dictionary) — Vũ Anh (GPL-3.0)
   - UD_Vietnamese-VTB (Universal Dependencies, CC BY-SA)
   - SCOWL (`en-wl/wordlist`, Kevin Atkinson) & Open English WordNet (`globalwordnet/english-wordnet`, CC BY 4.0)
4. Any changes you make to the dictionary data must also be distributed
   under CC BY-SA 4.0 (share-alike clause).
5. Your source code changes must still be GPL-3.0 (copyleft clause).

---

## What's *not* in our dictionary

vkey deliberately does **not** include data scraped from:

- Cambridge / Oxford / Merriam-Webster
- Lạc Việt / vdict.com / Soha
- glosbe.com or bab.la
- Anki shared decks of uncertain provenance
- The 109k-word `English-Vietnamese-Dictionary` GitHub repos that lack a
  clear LICENSE file (their data is widely believed to be scraped from
  commercial dictionaries)

If you're contributing to the lexicon, please only submit data you can
attribute to a source we can legally redistribute under CC BY-SA 4.0 or a
license compatible with it.

---

## Test fixtures

`vkeyTests/Fixtures/real-sentences.txt` holds news sentences taken from the
[UD_Vietnamese-VTB](https://github.com/UniversalDependencies/UD_Vietnamese-VTB) treebank
(Universal Dependencies, **CC BY-SA 4.0**; regenerate with `Tools/extract_vtb_sentences.py`).
It is used only by the opt-in measurement test `TypoRealTextMeasurementTests` and is **not**
bundled into the app.

---

## Questions

If you think we've made a mistake about attribution or licensing — please
open an issue at <https://github.com/tuanlongsav/vkey/issues>. We take
licensing seriously and will respond.
