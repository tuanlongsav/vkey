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
      Một từ ghép / thành ngữ 2–4 âm tiết mỗi dòng (vd "thành phố"), lấy từ
      undertheseanlp/dictionary, giữ mục mà MỌI âm tiết có trong tập trên.
      Script này chỉ ghi cụm TRẦN (không cột tần suất); `Tools/count_phrase_freq.py`
      đọc tệp đó rồi ghi lại thành `cụm<TAB>Zipf×100` theo Wikipedia tiếng Việt.
      Cờ `--phrases-only`: chỉ dựng lại tệp cụm, không đụng `autocorrect-syllables.tsv`
      (không cần wordfreq).

Nguồn & giấy phép:
  - undertheseanlp/dictionary (GPL-3.0), Vũ Anh — tổng hợp Hồ Ngọc Đức,
    tudientv, Wiktionary VN. https://github.com/undertheseanlp/dictionary
  - wordfreq, Robyn Speer (mã MIT; dữ liệu CC BY-SA 4.0).

Dùng:
    git clone --depth 1 https://github.com/undertheseanlp/dictionary.git <dir>
    python3 -m venv <venv> && <venv>/bin/pip install wordfreq
    <venv>/bin/python Tools/build_autocorrect_dict.py \\
        --underthesea <dir>/dictionary/words.txt

Dựng lại cụm rồi gắn tần suất:
    <venv>/bin/python Tools/build_autocorrect_dict.py --phrases-only \\
        --underthesea <dir>/dictionary/dictionary/words.txt
    <venv>/bin/python -I Tools/count_phrase_freq.py --parquet-dir <thư mục parquet>

Kết quả tất định: cùng đầu vào → cùng tệp (sắp xếp ổn định).

License: GPL-3.0 (như phần còn lại của dự án).
"""

from __future__ import annotations

import argparse
import gzip
import json
import sys
import unicodedata
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
FLOOR_ZIPF = 1.0
MAX_PHRASE_SYLLABLES = 4

# Từ loại hợp lệ khi nạp từ ghép/thành ngữ từ Wiktionary (Kaikki JSONL):
# loại danh từ riêng (`name`), chữ Hán (`character`), phiên âm (`romanization`), viết tắt.
KAIKKI_ALLOWED_POS = {
    "noun", "verb", "adj", "adv", "phrase", "proverb", "idiom",
    "conj", "prep", "pron", "intj", "num", "det", "particle", "classifier",
}
KAIKKI_BAD_TAGS = {
    "misspelling", "obsolete", "archaic", "dated",
    "abbreviation", "initialism", "acronym",
}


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


def load_kaikki_phrases(paths: list[Path], syllable_set: set[str]) -> set[str]:
    """Trích từ ghép / thành ngữ 2–4 âm tiết tiếng Việt từ dump Kaikki (`viwiktionary` / `enwiktionary`)."""
    phrases: set[str] = set()
    for path in paths:
        opener = gzip.open if str(path).endswith(".gz") else open
        with opener(path, "rt", encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if not line:
                    continue
                try:
                    obj = json.loads(line)
                except json.JSONDecodeError:
                    continue
                if obj.get("lang_code") != "vi":
                    continue
                if (obj.get("pos") or "").lower() not in KAIKKI_ALLOWED_POS:
                    continue
                raw_word = unicodedata.normalize("NFC", (obj.get("word") or "").strip())
                if not raw_word or any(c.isupper() for c in raw_word):
                    continue
                tokens = raw_word.split()
                if not 2 <= len(tokens) <= MAX_PHRASE_SYLLABLES:
                    continue
                if not all(t in syllable_set for t in tokens):
                    continue
                senses = obj.get("senses") or []
                if senses and all(bool(set(s.get("tags") or []) & KAIKKI_BAD_TAGS) for s in senses):
                    continue
                phrases.add(" ".join(tokens))
    return phrases


def load_ud_vtb_phrases(ud_dir: Path, syllable_set: set[str]) -> set[str]:
    """Trích từ ghép 2–4 âm tiết (không phải tên riêng PROPN) từ UD_Vietnamese-VTB (`*.conllu`)."""
    phrases: set[str] = set()
    for path in sorted(ud_dir.glob("*.conllu")):
        for line in path.read_text(encoding="utf-8").splitlines():
            if not line or line.startswith("#"):
                continue
            cols = line.split("\t")
            if len(cols) < 4 or "-" in cols[0] or "." in cols[0]:
                continue
            upos = cols[3].strip()
            if upos in ("PROPN", "PUNCT", "SYM", "X", "NUM"):
                continue
            form = unicodedata.normalize("NFC", cols[1].strip())
            if not form or any(c.isupper() for c in form):
                continue
            tokens = form.split()
            if 2 <= len(tokens) <= MAX_PHRASE_SYLLABLES and all(t in syllable_set for t in tokens):
                phrases.add(" ".join(tokens))
    return phrases


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--underthesea", type=Path, required=True, help="đường tới dictionary/words.txt")
    ap.add_argument("--kaikki", type=Path, action="append", default=[],
                    help="dump Kaikki JSONL/JSONL.GZ (lặp được, vd viwiktionary + enwiktionary)")
    ap.add_argument("--ud-vtb", type=Path, default=None,
                    help="thư mục UD_Vietnamese-VTB chứa *.conllu (bổ sung từ ghép chuẩn vàng)")
    ap.add_argument("--syllables", type=Path, default=REPO / "vkey/Resources/syllables.txt")
    ap.add_argument("--package", type=Path, default=REPO / "lexicon-update.json")
    ap.add_argument("--out-dir", type=Path, default=REPO / "vkey/Resources")
    ap.add_argument("--phrases-only", action="store_true",
                    help="chỉ ghi lại autocorrect-phrases.txt (không đụng autocorrect-syllables.tsv)")
    args = ap.parse_args(argv)

    syllables = load_syllables(args.syllables, args.package)
    syl_set = set(syllables)
    phrase_set = set(load_phrases(args.underthesea, syl_set))
    n_uts = len(phrase_set)
    if args.kaikki:
        kaikki_phrases = load_kaikki_phrases(args.kaikki, syl_set)
        added_k = len(kaikki_phrases - phrase_set)
        phrase_set |= kaikki_phrases
        print(f"kaikki: {len(kaikki_phrases)} cụm hợp lệ (+{added_k} mới ngoài underthesea)", file=sys.stderr)
    if args.ud_vtb:
        ud_phrases = load_ud_vtb_phrases(args.ud_vtb, syl_set)
        added_u = len(ud_phrases - phrase_set)
        phrase_set |= ud_phrases
        print(f"ud-vtb: {len(ud_phrases)} cụm hợp lệ (+{added_u} mới)", file=sys.stderr)
    # Khử trùng khoá dấu cũ/mới ngay từ khâu dựng từ điển nền (`AutocorrectDictionary` tra
    # cứu bất biến vị trí dấu thanh, nên lưu cả hai biến thể chỉ tốn đĩa và thời gian parse).
    from wiki_common import canonical_syllable_key  # noqa: PLC0415
    by_canon: dict[str, str] = {}
    for p in sorted(phrase_set):
        ck = " ".join(canonical_syllable_key(t) for t in p.split(" "))
        by_canon.setdefault(ck, p)
    phrases = sorted(by_canon.values())
    print(f"tổng từ điển cụm nền: {n_uts} (underthesea) → {len(phrases)} cụm (đã khử trùng dấu cũ/mới)", file=sys.stderr)

    phr_out = args.out_dir / "autocorrect-phrases.txt"
    phr_out.write_text("".join(f"{p}\n" for p in phrases), encoding="utf-8")

    if not args.phrases_only:
        freq_rows = syllable_frequencies(syllables)
        syl_out = args.out_dir / "autocorrect-syllables.tsv"
        syl_out.write_text("".join(f"{s}\t{f}\n" for s, f in freq_rows), encoding="utf-8")
        print(f"{syl_out.name}: {len(freq_rows)} âm tiết, {syl_out.stat().st_size} byte")

    by_len = {n: sum(1 for p in phrases if p.count(" ") == n - 1) for n in range(2, MAX_PHRASE_SYLLABLES + 1)}
    detail = ", ".join(f"{c} cụm {n} âm tiết" for n, c in by_len.items())
    print(f"{phr_out.name}: {len(phrases)} cụm ({detail}), {phr_out.stat().st_size} byte")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
