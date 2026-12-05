#!/usr/bin/env python3
"""
Tools/count_phrase_freq.py — gắn TẦN SUẤT vào từ điển cụm tự sửa nhúng trong app.

Đọc `vkey/Resources/autocorrect-phrases.txt` (cụm 2–4 âm tiết, do
`Tools/build_autocorrect_dict.py` dựng; dòng đã có cột tần suất vẫn đọc được), đếm
mỗi cụm trong văn bản Wikipedia tiếng Việt rồi GHI ĐÈ tệp đó thành

    cụm<TAB>N          N = round(Zipf × 100),  Zipf = log10(đếm / tổng_token × 1e9)

N có sàn 100 (Zipf 1.0, như `autocorrect-syllables.tsv`); cụm không gặp lần nào cũng
nhận 100. App chỉ nhúng bảng đếm này; dữ liệu Wikipedia KHÔNG đưa vào repo.

Cách đếm:
  - Cột `text` của từng bài; chuẩn hoá NFC + chữ thường.
  - Token = chuỗi chữ cái liền nhau. Xuống dòng, dấu câu, chữ số, ký hiệu đều NGẮT:
    n-gram 2–4 token chỉ lấy trong một đoạn token liên tiếp (không bắc qua câu).
  - Chỉ đếm n-gram có trong tập cụm (bộ nhớ nhỏ). Đếm cả tổng số token.
  - Các n-gram chồng nhau đều được đếm (vd "học sinh giỏi" cộng cho "học sinh" và
    "sinh giỏi" nếu cả hai là cụm).

Nguồn & giấy phép:
  - Wikipedia tiếng Việt, bản 20231101, qua dataset Hugging Face `wikimedia/wikipedia`
    (cấu hình `20231101.vi`). Văn bản © người đóng góp Wikipedia, CC BY-SA 4.0
    (https://creativecommons.org/licenses/by-sa/4.0/) và GFDL. Ở đây chỉ dùng số đếm
    tổng hợp, không chép văn bản.

Dùng:
    # tải vào một thư mục riêng, rỗng, NGOÀI repo
    mkdir -p <dir> && cd <dir> && for i in 0 1 2 3; do
      curl -sSLO https://huggingface.co/datasets/wikimedia/wikipedia/resolve/main/20231101.vi/train-0000$i-of-00004.parquet
    done
    python3 -m venv <venv> && <venv>/bin/pip install pyarrow
    <venv>/bin/python -I Tools/count_phrase_freq.py --parquet-dir <dir>

Kết quả tất định: cùng đầu vào → cùng tệp (đếm số nguyên, sắp xếp theo cụm).

License: GPL-3.0 (như phần còn lại của dự án).
"""

from __future__ import annotations

import argparse
import math
import os
import re
import sys
import unicodedata
from collections import Counter
from multiprocessing import Pool
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
FLOOR_N = 100  # Zipf 1.0 × 100
MIN_NGRAM, MAX_NGRAM = 2, 4

# Chữ cái (kể cả dấu rời U+0300–036F nếu NFC còn sót) | xuống dòng | ký tự khác không phải khoảng trắng.
_TOKEN = re.compile(r"(?:[^\W\d_]|[̀-ͯ])+|\n|[^\s]")
_LETTERS = re.compile(r"(?:[^\W\d_]|[̀-ͯ])+\Z")

_phrases: frozenset[str] = frozenset()
_prefixes: frozenset[str] = frozenset()
_firsts: frozenset[str] = frozenset()


def nfc_lower(text: str) -> str:
    return unicodedata.normalize("NFC", text.strip().lower())


def load_phrases(path: Path) -> list[str]:
    seen: set[str] = set()
    for line in path.read_text(encoding="utf-8").splitlines():
        p = nfc_lower(line.split("\t", 1)[0])
        tokens = p.split()
        if MIN_NGRAM <= len(tokens) <= MAX_NGRAM:
            seen.add(" ".join(tokens))
    return sorted(seen)


def _init_worker(phrases: list[str]) -> None:
    global _phrases, _prefixes, _firsts
    _phrases = frozenset(phrases)
    prefixes: set[str] = set()
    for p in phrases:
        t = p.split(" ")
        for k in range(1, len(t)):
            prefixes.add(" ".join(t[:k]))
    _prefixes = frozenset(prefixes)
    _firsts = frozenset(p.split(" ", 1)[0] for p in phrases)


def count_text(text: str, counts: Counter) -> int:
    """Cộng n-gram vào `counts`, trả về số token của `text`."""
    text = unicodedata.normalize("NFC", text).lower()
    total = 0
    run: list[str] = []

    def flush() -> None:
        n = len(run)
        for i in range(n - 1):
            if run[i] not in _firsts:
                continue
            gram = run[i]
            for j in range(i + 1, min(n, i + MAX_NGRAM)):
                gram = gram + " " + run[j]
                if gram in _phrases:
                    counts[gram] += 1
                if gram not in _prefixes:
                    break
        run.clear()

    for m in _TOKEN.finditer(text):
        tok = m.group()
        if _LETTERS.match(tok):
            total += 1
            run.append(tok)
        else:
            flush()
    flush()
    return total


def count_row_group(task: tuple[str, int]) -> tuple[Counter, int]:
    import pyarrow.parquet as pq  # type: ignore

    path, group = task
    counts: Counter = Counter()
    total = 0
    table = pq.ParquetFile(path).read_row_group(group, columns=["text"])
    for text in table.column("text").to_pylist():
        if text:
            total += count_text(text, counts)
    return counts, total


def zipf_n(count: int, total: int) -> int:
    if count <= 0:
        return FLOOR_N
    zipf = math.log10(count / total * 1e9)
    return max(FLOOR_N, int(round(zipf * 100)))


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--parquet-dir", type=Path, required=True, help="thư mục chứa train-*.parquet")
    ap.add_argument("--phrases", type=Path, default=REPO / "vkey/Resources/autocorrect-phrases.txt")
    ap.add_argument("--out", type=Path, default=None, help="mặc định ghi đè --phrases")
    ap.add_argument("--workers", type=int, default=max(1, (os.cpu_count() or 2) - 2))
    args = ap.parse_args(argv)
    out = args.out or args.phrases

    import pyarrow.parquet as pq  # type: ignore

    files = sorted(args.parquet_dir.glob("*.parquet"))
    if not files:
        sys.exit(f"không có *.parquet trong {args.parquet_dir}")
    phrases = load_phrases(args.phrases)
    tasks = [(str(f), g) for f in files for g in range(pq.ParquetFile(f).num_row_groups)]
    print(f"{len(phrases)} cụm, {len(files)} tệp, {len(tasks)} nhóm dòng", file=sys.stderr)

    counts: Counter = Counter()
    total = 0
    with Pool(args.workers, initializer=_init_worker, initargs=(phrases,)) as pool:
        for done, (c, t) in enumerate(pool.imap_unordered(count_row_group, tasks, chunksize=4), 1):
            counts.update(c)
            total += t
            if done % 100 == 0:
                print(f"  {done}/{len(tasks)}", file=sys.stderr)

    rows = [(p, zipf_n(counts.get(p, 0), total)) for p in phrases]
    tmp = out.with_name(out.name + ".tmp")
    tmp.write_text("".join(f"{p}\t{n}\n" for p, n in rows), encoding="utf-8")
    tmp.replace(out)

    seen = sum(1 for p in phrases if counts.get(p, 0) > 0)
    print(f"tổng token: {total}")
    print(f"{out.name}: {len(rows)} cụm ({seen} gặp ≥ 1 lần, {len(rows) - seen} không gặp), {out.stat().st_size} byte")
    for n in range(MIN_NGRAM, MAX_NGRAM + 1):
        print(f"  {n} âm tiết: {sum(1 for p, _ in rows if p.count(' ') == n - 1)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
