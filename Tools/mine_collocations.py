#!/usr/bin/env python3
"""
Tools/mine_collocations.py — thêm CỤM HAY ĐI VỚI NHAU (collocation) từ Wikipedia tiếng
Việt vào từ điển cụm tự sửa `vkey/Resources/autocorrect-phrases.txt`.

Từ điển cụm do `Tools/build_autocorrect_dict.py` dựng chỉ có từ ghép / thành ngữ chuẩn,
nên thiếu các cụm rất hay gặp nhưng không phải mục từ ("sinh giỏi", "học sinh giỏi",
"ngày mai"…). Script này đếm n-gram âm tiết trên Wikipedia và thêm những cụm:

  * bigram (2 âm tiết, cả hai là âm tiết có tần suất thực trong
    `autocorrect-syllables.tsv`): đếm ≥ --min-bigram và PMI ≥ --min-pmi;
  * trigram = một từ ghép 2 âm tiết có trong từ điển + một âm tiết trước / sau nó
    ("học sinh" + "giỏi"): đếm ≥ --min-trigram và PMI(từ ghép ; âm tiết thêm) ≥
    --min-pmi-trigram. Cần trigram vì `PhraseSegmenter` không cho bigram chồng lên một cụm
    đã trọn ("học sinh" | "sinh giỏi") ăn điểm.

Lọc chỗ nối giữa hai từ ghép (rác của văn bản mẫu: "mô tả | khoa học" sinh ra "tả khoa"):
âm tiết ở MÉP của cụm mới (mép trái của bigram / âm tiết thêm vào trigram) không được là
"âm tiết dính" — âm tiết mà ≥ --bound-ratio số lần gặp nằm ở phía tương ứng của một từ
ghép trong từ điển ("tả" gần như luôn là đuôi của "mô tả" / "miêu tả").

Cụm thêm vào mang tần suất `Zipf × 100` như mọi dòng khác, rồi cả tệp được sắp lại.
Chạy SAU `build_autocorrect_dict.py --phrases-only` và `count_phrase_freq.py` (hai
bước đó dựng lại tệp từ từ điển, xoá các cụm thêm ở đây).

Cách tách token giống `count_phrase_freq.py`: NFC + chữ thường, token là chuỗi chữ cái
liền nhau, mọi thứ khác (dấu câu, chữ số, xuống dòng) ngắt n-gram.

Nguồn & giấy phép: Wikipedia tiếng Việt bản 20231101 (Hugging Face `wikimedia/wikipedia`,
`20231101.vi`), CC BY-SA 4.0 / GFDL — chỉ dùng số đếm tổng hợp. Tải dữ liệu: xem
`count_phrase_freq.py`.

Dùng:
    <venv>/bin/python -I Tools/mine_collocations.py --parquet-dir <dir> [--dry-run]

Kết quả tất định (đếm số nguyên, sắp theo cụm). License: GPL-3.0.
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
FLOOR_N = 100

_TOKEN = re.compile(r"(?:[^\W\d_]|[̀-ͯ])+|\n|[^\s]")
_LETTERS = re.compile(r"(?:[^\W\d_]|[̀-ͯ])+\Z")

_syllables: frozenset[str] = frozenset()
_pairs: frozenset[str] = frozenset()  # lượt 2: bigram được phép làm hai nửa của trigram


def nfc_lower(text: str) -> str:
    return unicodedata.normalize("NFC", text.strip().lower())


def runs(text: str):
    """Các đoạn token liên tiếp (đã NFC + chữ thường)."""
    text = unicodedata.normalize("NFC", text).lower()
    run: list[str] = []
    for m in _TOKEN.finditer(text):
        tok = m.group()
        if _LETTERS.match(tok):
            run.append(tok)
        else:
            if run:
                yield run
            run = []
    if run:
        yield run


def _init(syllables: list[str], pairs: list[str]) -> None:
    global _syllables, _pairs
    _syllables = frozenset(syllables)
    _pairs = frozenset(pairs)


def _texts(task: tuple[str, int]):
    import pyarrow.parquet as pq  # type: ignore

    path, group = task
    table = pq.ParquetFile(path).read_row_group(group, columns=["text"])
    for text in table.column("text").to_pylist():
        if text:
            yield text


def pass1(task: tuple[str, int]) -> tuple[Counter, Counter, int]:
    uni: Counter = Counter()
    bi: Counter = Counter()
    total = 0
    for text in _texts(task):
        for run in runs(text):
            total += len(run)
            prev = None
            for tok in run:
                if tok in _syllables:
                    uni[tok] += 1
                    if prev is not None:
                        bi[prev + " " + tok] += 1
                    prev = tok
                else:
                    prev = None
    return uni, bi, total


def pass2(task: tuple[str, int]) -> Counter:
    """Trigram có hai âm tiết đầu hoặc hai âm tiết cuối là từ ghép trong từ điển."""
    tri: Counter = Counter()
    for text in _texts(task):
        for run in runs(text):
            for i in range(len(run) - 2):
                a, b, c = run[i], run[i + 1], run[i + 2]
                if c not in _syllables or a not in _syllables:
                    continue
                if (a + " " + b) in _pairs or (b + " " + c) in _pairs:
                    tri[a + " " + b + " " + c] += 1
    return tri


def zipf_n(count: int, total: int) -> int:
    if count <= 0:
        return FLOOR_N
    return max(FLOOR_N, int(round(math.log10(count / total * 1e9) * 100)))


def pmi(joint: int, left: int, right: int, total: int) -> float:
    return math.log2(joint * total / (left * right))


def run_pool(fn, tasks, workers, init_args):
    with Pool(workers, initializer=_init, initargs=init_args) as pool:
        for done, result in enumerate(pool.imap_unordered(fn, tasks, chunksize=4), 1):
            if done % 100 == 0:
                print(f"  {done}/{len(tasks)}", file=sys.stderr)
            yield result


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--parquet-dir", type=Path, required=True)
    ap.add_argument("--phrases", type=Path, default=REPO / "vkey/Resources/autocorrect-phrases.txt")
    ap.add_argument("--syllables", type=Path, default=REPO / "vkey/Resources/autocorrect-syllables.tsv")
    ap.add_argument("--out", type=Path, default=None, help="mặc định ghi đè --phrases")
    ap.add_argument("--min-bigram", type=int, default=500)
    ap.add_argument("--min-pmi", type=float, default=4.0)
    ap.add_argument("--min-trigram", type=int, default=300)
    ap.add_argument("--min-pmi-trigram", type=float, default=4.0)
    ap.add_argument("--bound-ratio", type=float, default=0.5)
    ap.add_argument("--dump", type=Path, default=None, help="ghi danh sách cụm thêm (kèm đếm, PMI) để soát")
    ap.add_argument("--dry-run", action="store_true", help="chỉ in thống kê, không ghi tệp cụm")
    ap.add_argument("--workers", type=int, default=max(1, (os.cpu_count() or 2) - 2))
    args = ap.parse_args(argv)
    out = args.out or args.phrases

    import pyarrow.parquet as pq  # type: ignore

    files = sorted(args.parquet_dir.glob("*.parquet"))
    if not files:
        sys.exit(f"không có *.parquet trong {args.parquet_dir}")
    tasks = [(str(f), g) for f in files for g in range(pq.ParquetFile(f).num_row_groups)]

    existing: dict[str, int] = {}
    for line in args.phrases.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        key, _, n = line.partition("\t")
        existing[nfc_lower(key)] = int(n) if n.strip() else FLOOR_N
    syllables = []
    for line in args.syllables.read_text(encoding="utf-8").splitlines():
        key, _, n = line.partition("\t")
        if n.strip() and int(n) > FLOOR_N:
            syllables.append(nfc_lower(key))
    print(f"{len(existing)} cụm sẵn có, {len(syllables)} âm tiết có tần suất thực", file=sys.stderr)

    # Lượt 1: âm tiết đơn + bigram.
    uni: Counter = Counter()
    bi: Counter = Counter()
    total = 0
    for u, b, t in run_pool(pass1, tasks, args.workers, (syllables, [])):
        uni.update(u)
        bi.update(b)
        total += t
    print(f"tổng token {total}, {len(bi)} bigram khác nhau", file=sys.stderr)

    # Âm tiết dính: tỉ lệ số lần là đuôi (`tail`) / đầu (`head`) của một từ ghép 2 âm tiết.
    dict2 = [p.split(" ") for p in existing if p.count(" ") == 1]
    tail: Counter = Counter()
    head: Counter = Counter()
    for x, y in dict2:
        c = bi.get(x + " " + y, 0)
        tail[y] += c
        head[x] += c

    def bound_tail(s: str) -> bool:  # `s` thường đứng cuối một từ ghép
        return uni[s] > 0 and tail[s] / uni[s] >= args.bound_ratio

    def bound_head(s: str) -> bool:  # `s` thường đứng đầu một từ ghép
        return uni[s] > 0 and head[s] / uni[s] >= args.bound_ratio

    added: dict[str, tuple[int, float]] = {}
    for gram, c in bi.items():
        if c < args.min_bigram or gram in existing:
            continue
        a, b = gram.split(" ")
        if bound_tail(a) or bound_head(b):
            continue
        score = pmi(c, uni[a], uni[b], total)
        if score >= args.min_pmi:
            added[gram] = (c, score)
    n_bi = len(added)

    # Lượt 2: từ ghép 2 âm tiết + một âm tiết trước / sau.
    pairs = sorted(" ".join(p) for p in dict2)
    pair_set = set(pairs)
    tri: Counter = Counter()
    for t in run_pool(pass2, tasks, args.workers, (syllables, pairs)):
        tri.update(t)
    for gram, c in tri.items():
        if c < args.min_trigram or gram in existing:
            continue
        a, b, z = gram.split(" ")
        best = None
        if (a + " " + b) in pair_set and not bound_head(z):
            best = pmi(c, bi.get(a + " " + b, 0) or 1, uni[z] or 1, total)
        if (b + " " + z) in pair_set and not bound_tail(a):
            s2 = pmi(c, uni[a] or 1, bi.get(b + " " + z, 0) or 1, total)
            best = s2 if best is None else max(best, s2)
        if best is not None and best >= args.min_pmi_trigram:
            added[gram] = (c, best)
    n_tri = len(added) - n_bi

    if args.dump:
        args.dump.write_text(
            "".join(f"{g}\t{c}\t{s:.2f}\n" for g, (c, s) in sorted(added.items(), key=lambda kv: -kv[1][0])),
            encoding="utf-8")
    print(f"thêm {n_bi} bigram, {n_tri} trigram")
    if args.dry_run:
        return 0

    merged = dict(existing)
    for gram, (c, _) in added.items():
        merged[gram] = zipf_n(c, total)
    tmp = out.with_name(out.name + ".tmp")
    tmp.write_text("".join(f"{p}\t{n}\n" for p, n in sorted(merged.items())), encoding="utf-8")
    tmp.replace(out)
    print(f"{out.name}: {len(merged)} cụm, {out.stat().st_size} byte")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
