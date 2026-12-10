#!/usr/bin/env python3
"""
Tools/count_bigrams.py — đếm cặp âm tiết KỀ NHAU trên Wikipedia tiếng Việt và xuất bảng nhị phân
`vkey/Resources/autocorrect-bigrams.bin` cho bộ tự sửa của app (xếp hạng ứng viên theo ngữ cảnh
cặp, không chỉ theo cụm từ điển).

Cách đếm:
  - Từ vựng = cột 1 của `vkey/Resources/autocorrect-syllables.tsv` (bỏ dòng `#`), đổi sang khoá
    chuẩn `wiki_common.canonical_syllable_key` (bất biến vị trí dấu thanh, dạng `hoa2`), khử trùng,
    sắp theo codepoint Unicode tăng dần -> index 0..V-1 (V ≤ 65535, vì vế phải là u16). Việc đếm
    theo khoá chuẩn; còn chuỗi LƯU trong tệp là CÁCH VIẾT THẬT (NFC, chữ thường) của âm tiết: với mỗi
    khoá chuẩn, cách viết đầu tiên gặp trong cột 1 của `autocorrect-syllables.tsv` (Swift không đọc
    được khoá có chữ số thanh ở cuối).
  - Bài Wikipedia ĐÃ LỌC bot stub (`wiki_common.clean_wiki_text`); mỗi bài tách thành các đoạn token
    liền nhau (`wiki_common.token_runs`: dấu câu / xuống dòng ngắt). Token ngoài từ vựng là chỗ NGẮT.
  - Unigram: mọi token thuộc từ vựng. Cặp (a, b): hai token liền kề cùng thuộc từ vựng.
  - N = tổng số token thuộc từ vựng đã đếm.
  - Chỉ giữ cặp có count ≥ minCount. Mặc định minCount = số nhỏ nhất ≥ 2 sao cho tệp
    ≤ 1.500.000 byte (`--max-bytes`); `--min-count` ghi đè.

Định dạng `autocorrect-bigrams.bin` (little-endian, số nguyên không dấu):
  1. Header 32 byte: `VKBG` · version u32 = 1 · V u32 · P u32 · N u64 · minCount u32 · vocabBytes u32.
  2. Khối từ vựng `vocabBytes` byte: V chuỗi UTF-8 (cách viết thật, xem trên) theo thứ tự index, mỗi chuỗi kết bằng `\\n`, rồi đệm
     0x00 tới khi độ dài chia hết cho 4 (đã tính trong vocabBytes).
  3. Unigram: V × u32 (bão hoà ở 2^32−1).
  4. Row offsets: (V+1) × u32; cặp vế trái i nằm ở [offset[i], offset[i+1]); offset[V] = P.
  5. Vế phải: P × u16, mỗi hàng tăng dần.
  6. Giá trị: P × u8 = min(255, round(log2(count) × 8)).
  Tổng = 32 + vocabBytes + 4V + 4(V+1) + 2P + P.

Chạy lại khi `autocorrect-syllables.tsv` đổi (index phụ thuộc từ vựng). Tất định: cùng dữ liệu ->
cùng byte. Ghi tệp tạm rồi đổi tên.

  python3 -m venv /tmp/vkey-venv && /tmp/vkey-venv/bin/pip install pyarrow
  /tmp/vkey-venv/bin/python -I Tools/count_bigrams.py \\
      --parquet-dir /Volumes/DATA/Claude/_du-lieu/wikipedia-vi-20231101

Nguồn & giấy phép:
  - Wikipedia tiếng Việt, bản 20231101 (`wikimedia/wikipedia`, `20231101.vi`),
    CC BY-SA 4.0 / GFDL. Chỉ nhúng số đếm tổng hợp, không chép văn bản.

License: GPL-3.0 (như phần còn lại của dự án).
"""

from __future__ import annotations

import argparse
import math
import os
import struct
import sys
import time
from array import array
from collections import Counter
from multiprocessing import Pool
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from wiki_common import canonical_syllable_key, clean_wiki_text, nfc_lower, token_runs  # noqa: E402

REPO = Path(__file__).resolve().parent.parent
MAGIC = b"VKBG"
VERSION = 1
HEADER_SIZE = 32
MAX_VOCAB = 65535
U32_MAX = 2**32 - 1
TABLE_MIN_COUNTS = (2, 3, 4, 5, 6, 8, 10, 15, 20)
SAMPLE_PAIRS = ("quan trọng", "học sinh", "quốc gia", "việt nam", "công ty")

_index: dict[str, int] = {}
_V: int = 0
_filter_bots: bool = True


def load_vocab(path: Path) -> tuple[list[str], list[str]]:
    """Trả (khoá chuẩn sắp tăng dần, cách viết thật cùng index = cách viết đầu tiên gặp trong tệp)."""
    first: dict[str, str] = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        if not line or line.startswith("#"):
            continue
        word = line.split("\t", 1)[0].strip()
        if word:
            first.setdefault(canonical_syllable_key(word), nfc_lower(word))
    keys = sorted(first)
    return keys, [first[k] for k in keys]


def _init_worker(vocab: list[str], filter_bots: bool) -> None:
    global _index, _V, _filter_bots
    _index = {k: i for i, k in enumerate(vocab)}
    _V = len(vocab)
    _filter_bots = filter_bots


def count_row_group(task: tuple[str, int]) -> tuple[Counter, Counter, int, int, int]:
    import pyarrow.parquet as pq  # type: ignore

    path, group = task
    pairs: Counter = Counter()
    unis: Counter = Counter()
    kept = skipped = 0
    index, V = _index, _V

    table = pq.ParquetFile(path).read_row_group(group, columns=["text"])
    for raw_text in table.column("text").to_pylist():
        text = clean_wiki_text(raw_text, filter_bots=_filter_bots)
        if text is None:
            skipped += 1
            continue
        kept += 1
        for run in token_runs(text):
            prev = -1
            for tok in run:
                cur = index.get(canonical_syllable_key(tok), -1)
                if cur >= 0:
                    unis[cur] += 1
                    if prev >= 0:
                        pairs[prev * V + cur] += 1
                prev = cur
    return pairs, unis, kept, skipped, 0


def quantize(count: int) -> int:
    return min(255, int(round(math.log2(count) * 8)))


def file_size(V: int, vocab_bytes: int, P: int) -> int:
    return HEADER_SIZE + vocab_bytes + 4 * V + 4 * (V + 1) + 3 * P


def vocab_block(surfaces: list[str]) -> bytes:
    blob = b"".join(k.encode("utf-8") + b"\n" for k in surfaces)
    return blob + b"\x00" * (-len(blob) % 4)


def le_array(typecode: str, values) -> bytes:
    a = array(typecode, values)
    if sys.byteorder == "big":
        a.byteswap()
    return a.tobytes()


def build_file(surfaces: list[str], unis: list[int], pairs: dict[int, int], N: int, min_count: int) -> bytes:
    V = len(surfaces)
    kept = sorted(code for code, c in pairs.items() if c >= min_count)
    P = len(kept)
    vb = vocab_block(surfaces)
    offsets = [0] * (V + 1)
    rights = array("H")
    values = bytearray()
    for code in kept:
        a, b = divmod(code, V)
        offsets[a + 1] += 1
        rights.append(b)
        values.append(quantize(pairs[code]))
    for i in range(V):
        offsets[i + 1] += offsets[i]
    assert offsets[V] == P
    if sys.byteorder == "big":
        rights.byteswap()
    header = struct.pack("<4sIIIQII", MAGIC, VERSION, V, P, N, min_count, len(vb))
    uni_sat = [min(u, U32_MAX) for u in unis]
    data = header + vb + le_array("I", uni_sat) + le_array("I", offsets) + rights.tobytes() + bytes(values)
    assert len(data) == file_size(V, len(vb), P), "kích thước không khớp công thức"
    return data


def read_back(data: bytes):
    """Đọc ngược tệp theo đúng định dạng; trả (vocab, unigram, offsets, rights, values, header)."""
    magic, ver, V, P, N, min_count, vbytes = struct.unpack_from("<4sIIIQII", data, 0)
    assert magic == MAGIC and ver == VERSION, "magic/version sai"
    pos = HEADER_SIZE
    vb = data[pos:pos + vbytes]
    pos += vbytes
    assert vbytes % 4 == 0
    vocab = vb.rstrip(b"\x00").decode("utf-8").split("\n")[:-1]
    assert len(vocab) == V, "số chuỗi từ vựng sai"
    uni = struct.unpack_from(f"<{V}I", data, pos)
    pos += 4 * V
    offs = struct.unpack_from(f"<{V + 1}I", data, pos)
    pos += 4 * (V + 1)
    rights = struct.unpack_from(f"<{P}H", data, pos)
    pos += 2 * P
    vals = data[pos:pos + P]
    pos += P
    assert pos == len(data), "dư/thiếu byte"
    assert offs[0] == 0 and offs[V] == P and all(offs[i] <= offs[i + 1] for i in range(V))
    for i in range(V):
        row = rights[offs[i]:offs[i + 1]]
        assert all(row[k] < row[k + 1] for k in range(len(row) - 1)), f"hàng {i} không tăng dần"
    return vocab, uni, offs, rights, vals, (V, P, N, min_count)


def lookup(vocab_idx: dict[str, int], offs, rights, vals, a: str, b: str):
    import bisect
    ia, ib = vocab_idx.get(a), vocab_idx.get(b)
    if ia is None or ib is None:
        return None
    lo, hi = offs[ia], offs[ia + 1]
    k = bisect.bisect_left(rights, ib, lo, hi)
    if k < hi and rights[k] == ib:
        return vals[k]
    return None


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--parquet-dir", type=Path, required=True, help="thư mục chứa train-*.parquet")
    ap.add_argument("--syllables", type=Path, default=REPO / "vkey/Resources/autocorrect-syllables.tsv")
    ap.add_argument("--out", type=Path, default=REPO / "vkey/Resources/autocorrect-bigrams.bin")
    ap.add_argument("--min-count", type=int, default=0, help="ghi đè minCount (mặc định tự chọn theo --max-bytes)")
    ap.add_argument("--max-bytes", type=int, default=1_500_000)
    ap.add_argument("--workers", type=int, default=max(1, (os.cpu_count() or 2) - 2))
    ap.add_argument("--limit-row-groups", type=int, default=0, help="chỉ đọc N row group đầu (kiểm nhanh)")
    ap.add_argument("--keep-bots", action="store_true", help="không lọc bài bot stub")
    args = ap.parse_args(argv)

    import pyarrow.parquet as pq  # type: ignore

    vocab, surfaces = load_vocab(args.syllables)
    V = len(vocab)
    if V == 0 or V > MAX_VOCAB:
        print(f"lỗi: V = {V} ngoài (0, {MAX_VOCAB}]", file=sys.stderr)
        return 1
    files = sorted(args.parquet_dir.glob("train-*.parquet"))
    if not files:
        print(f"lỗi: không có train-*.parquet trong {args.parquet_dir}", file=sys.stderr)
        return 1
    tasks = [(str(f), g) for f in files for g in range(pq.ParquetFile(f).num_row_groups)]
    if args.limit_row_groups:
        tasks = tasks[: args.limit_row_groups]
    print(f"V = {V}; {len(files)} tệp, {len(tasks)} row group, {args.workers} worker", file=sys.stderr)

    t0 = time.time()
    pairs: Counter = Counter()
    unis: Counter = Counter()
    kept = skipped = 0
    with Pool(args.workers, initializer=_init_worker, initargs=(vocab, not args.keep_bots)) as pool:
        for done, (pc, uc, k, s, _) in enumerate(pool.imap_unordered(count_row_group, tasks, chunksize=2), 1):
            pairs.update(pc)
            unis.update(uc)
            kept += k
            skipped += s
            if done % 100 == 0 or done == len(tasks):
                print(f"  {done}/{len(tasks)} row group, {len(pairs):,} cặp, {time.time() - t0:.0f}s", file=sys.stderr)

    uni_list = [unis.get(i, 0) for i in range(V)]
    N = sum(uni_list)
    vb_len = len(vocab_block(surfaces))

    hist = Counter(pairs.values())
    max_c = max(hist) if hist else 0

    def pairs_at(m: int) -> int:
        return sum(n for c, n in hist.items() if c >= m)

    print("minCount | P | kích thước (byte)")
    for m in TABLE_MIN_COUNTS:
        P = pairs_at(m)
        print(f"{m:>8} | {P:>9,} | {file_size(V, vb_len, P):>10,}")

    if args.min_count:
        min_count = args.min_count
    else:
        min_count = next(
            (m for m in range(2, max_c + 2) if file_size(V, vb_len, pairs_at(m)) <= args.max_bytes), None
        )
        if min_count is None:
            print("lỗi: không có minCount nào cho tệp ≤ --max-bytes", file=sys.stderr)
            return 1

    data = build_file(surfaces, uni_list, pairs, N, min_count)
    tmp = args.out.with_name(args.out.name + ".tmp")
    tmp.write_bytes(data)
    os.replace(tmp, args.out)

    import hashlib
    P = pairs_at(min_count)
    print(f"bài giữ/bỏ: {kept:,} / {skipped:,}; N = {N:,}; V = {V}; P = {P:,}; minCount = {min_count}")
    print(f"tệp: {args.out} — {len(data):,} byte; sha256 {hashlib.sha256(data).hexdigest()}")

    print("20 cặp nhiều nhất:")
    for code, c in sorted(pairs.items(), key=lambda kv: (-kv[1], kv[0]))[:20]:
        a, b = divmod(code, V)
        print(f"  {surfaces[a]} {surfaces[b]}\t{c:,}")

    # Tự kiểm: đọc ngược tệp vừa ghi từ đĩa.
    rv, runi, offs, rights, vals, (hV, hP, hN, hmin) = read_back(args.out.read_bytes())
    assert rv == surfaces and [canonical_syllable_key(w) for w in rv] == vocab and hV == V and hP == P and hN == N and hmin == min_count, "header/từ vựng lệch"
    assert list(runi) == [min(u, U32_MAX) for u in uni_list], "unigram lệch"
    vidx = {canonical_syllable_key(w): i for i, w in enumerate(rv)}
    ok = True
    for sample in SAMPLE_PAIRS:
        a, b = (canonical_syllable_key(w) for w in sample.split())
        ia, ib = vidx.get(a), vidx.get(b)
        if ia is None or ib is None:
            print(f"  tự kiểm {sample!r}: không thuộc từ vựng"); ok = False; continue
        c = pairs.get(ia * V + ib, 0)
        q = lookup(vidx, offs, rights, vals, a, b)
        if c < min_count:
            good = q is None
            print(f"  tự kiểm {sample!r}: count {c} < minCount, tệp: {q} -> {'ĐẠT' if good else 'LỖI'}")
        else:
            err = abs(q / 8 - math.log2(c)) if q is not None else None
            good = q is not None and err <= 1 / 16 + 1e-9
            print(f"  tự kiểm {sample!r}: count {c:,} -> byte {q} (2^{q / 8 if q is not None else '?'}), "
                  f"sai số {err if err is None else round(err, 4)} bit -> {'ĐẠT' if good else 'LỖI'}")
        ok &= good
    print("tự kiểm đọc ngược: " + ("ĐẠT" if ok else "LỖI"))
    return 0 if ok else 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
