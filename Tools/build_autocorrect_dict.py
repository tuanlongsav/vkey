#!/usr/bin/env python3
"""
Tools/build_autocorrect_dict.py — dựng TỪ ĐIỂN TỰ SỬA nhúng trong app.

Từ điển này chỉ phục vụ xếp hạng ứng viên khi tự sửa từ gõ thừa / lặp phím
(`Packages/VKeyCore/Sources/VKeyCore/Input/TypoCorrector.swift`), tách khỏi từ điển cá nhân. Hai tệp:

  vkey/Resources/autocorrect-syllables.tsv
      `âm tiết<TAB>tần suất` — tần suất là Zipf × 100 (số nguyên) theo
      wordfreq ('vi'); âm tiết không có tần suất nhận mức sàn FLOOR_ZIPF.
      Tập âm tiết = Resources/syllables.txt ∪ `vietnamese[]` của
      lexicon-update.json (chỉ mục một token toàn chữ cái).

  vkey/Resources/autocorrect-phrases.txt
      Một từ ghép 2–3 âm tiết mỗi dòng (vd "thành phố"), lấy từ
      undertheseanlp/dictionary, giữ mục mà MỌI âm tiết có trong tập trên.

Nguồn & giấy phép:
  - undertheseanlp/dictionary (GPL-3.0), Vũ Anh — tổng hợp Hồ Ngọc Đức,
    tudientv, Wiktionary VN. https://github.com/undertheseanlp/dictionary
  - wordfreq, Robyn Speer (mã MIT; dữ liệu CC BY-SA 4.0).

Dùng:
    git clone --depth 1 https://github.com/undertheseanlp/dictionary.git <dir>
    python3 -m venv <venv> && <venv>/bin/pip install wordfreq
    <venv>/bin/python Tools/build_autocorrect_dict.py \\
        --underthesea <dir>/dictionary/words.txt

Kết quả tất định: cùng đầu vào → cùng tệp (sắp xếp ổn định).

License: GPL-3.0 (như phần còn lại của dự án).
"""

from __future__ import annotations

import argparse
import json
import sys
import unicodedata
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
FLOOR_ZIPF = 1.0
MAX_PHRASE_SYLLABLES = 3


def nfc_lower(text: str) -> str:
    return unicodedata.normalize("NFC", text.strip().lower())


def is_word_token(token: str) -> bool:
    return bool(token) and all(c.isalpha() for c in token)


def load_syllables(syllables_txt: Path, package_json: Path | None) -> list[str]:
    ordered: list[str] = []
    seen: set[str] = set()
    for line in syllables_txt.read_text(encoding="utf-8").splitlines():
        s = nfc_lower(line)
        if is_word_token(s) and s not in seen:
            seen.add(s)
            ordered.append(s)
    if package_json and package_json.exists():
        pkg = json.loads(package_json.read_text(encoding="utf-8"))
        for w in sorted(pkg.get("vietnamese", [])):
            s = nfc_lower(w)
            if " " not in s and is_word_token(s) and s not in seen:
                seen.add(s)
                ordered.append(s)
    return ordered


def syllable_frequencies(syllables: list[str]) -> list[tuple[str, int]]:
    try:
        from wordfreq import zipf_frequency  # type: ignore
    except ImportError:
        sys.exit("cần `pip install wordfreq` (xem docstring)")
    rows = []
    for s in syllables:
        z = zipf_frequency(s, "vi")
        rows.append((s, int(round(max(z, FLOOR_ZIPF) * 100))))
    rows.sort(key=lambda r: (-r[1], r[0]))
    return rows


def load_phrases(words_jsonl: Path, syllable_set: set[str]) -> list[str]:
    phrases: set[str] = set()
    with words_jsonl.open(encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            try:
                obj = json.loads(line)
            except json.JSONDecodeError:
                continue
            text = nfc_lower(obj.get("text") or "")
            tokens = text.split()
            if not 2 <= len(tokens) <= MAX_PHRASE_SYLLABLES:
                continue
            if all(t in syllable_set for t in tokens):
                phrases.add(" ".join(tokens))
    return sorted(phrases)


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--underthesea", type=Path, required=True, help="đường tới dictionary/words.txt")
    ap.add_argument("--syllables", type=Path, default=REPO / "vkey/Resources/syllables.txt")
    ap.add_argument("--package", type=Path, default=REPO / "lexicon-update.json")
    ap.add_argument("--out-dir", type=Path, default=REPO / "vkey/Resources")
    args = ap.parse_args(argv)

    syllables = load_syllables(args.syllables, args.package)
    freq_rows = syllable_frequencies(syllables)
    phrases = load_phrases(args.underthesea, set(syllables))

    syl_out = args.out_dir / "autocorrect-syllables.tsv"
    phr_out = args.out_dir / "autocorrect-phrases.txt"
    syl_out.write_text("".join(f"{s}\t{f}\n" for s, f in freq_rows), encoding="utf-8")
    phr_out.write_text("".join(f"{p}\n" for p in phrases), encoding="utf-8")

    two = sum(1 for p in phrases if p.count(" ") == 1)
    print(f"{syl_out.name}: {len(freq_rows)} âm tiết, {syl_out.stat().st_size} byte")
    print(f"{phr_out.name}: {len(phrases)} cụm ({two} hai âm tiết, {len(phrases) - two} ba âm tiết), "
          f"{phr_out.stat().st_size} byte")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
