#!/usr/bin/env python3
"""
Tools/count_phrase_freq.py — gắn TẦN SUẤT vào từ điển cụm tự sửa nhúng trong app
(và tuỳ chọn cập nhật tần suất âm tiết trong `autocorrect-syllables.tsv`).

Đọc `vkey/Resources/autocorrect-phrases.txt` (cụm 2–4 âm tiết, do
`Tools/build_autocorrect_dict.py` dựng), đếm mỗi cụm trên Wikipedia tiếng Việt ĐÃ LỌC
bài stub sinh học/thiên văn tạo tự động (`wiki_common.clean_wiki_text`) rồi GHI ĐÈ tệp
thành `cụm<TAB>N` (`N = round(Zipf × 100)`, sàn 100).

Tính năng:
  - Lọc bài bot stub (`--keep-bots` để tắt nếu cần so sánh).
  - Gộp tần suất dấu thanh kiểu cũ/mới (`hòa nhạc` + `hoà nhạc`) theo khoá chuẩn
    `canonical_syllable_key` để biến thể kiểu mới không bị rớt tần suất sàn.
  - `--update-syllables` / `--syllables-only`: giữ nguyên thang tần suất đời thường cân
    bằng của `wordfreq('vi')` (chỉ gộp `max` giữa biến thể dấu cũ/mới trong cùng `wordfreq`),
    và chỉ cứu các âm tiết CÓ DẤU tiếng Việt đang ở sàn 100 từ Wikipedia sạch khi đạt ngưỡng
    tần suất rõ rệt (`--min-wiki-rescue-zipf`, mặc định 300 = Zipf 3.0). Tránh để thiên lệch
    bách khoa toàn thư của Wikipedia đẩy `quân` vượt `quan` hay nâng âm tiết hiếm (`gioi`,
    `khoong`) khỏi sàn 100.

Nguồn & giấy phép:
  - Wikipedia tiếng Việt, bản 20231101 (`wikimedia/wikipedia`, `20231101.vi`),
    CC BY-SA 4.0 / GFDL. Chỉ nhúng số đếm tổng hợp, không chép văn bản.

License: GPL-3.0 (như phần còn lại của dự án).
"""

from __future__ import annotations

import argparse
import math
import os
import sys
from collections import Counter
from multiprocessing import Pool
from pathlib import Path

from wiki_common import canonical_syllable_key, clean_wiki_text, nfc_lower, token_runs

REPO = Path(__file__).resolve().parent.parent
FLOOR_N = 100  # Zipf 1.0 × 100
MIN_NGRAM, MAX_NGRAM = 2, 4

_phrases: frozenset[str] = frozenset()
_prefixes: frozenset[str] = frozenset()
_firsts: frozenset[str] = frozenset()
_syllables: frozenset[str] = frozenset()
_filter_bots: bool = True


def load_phrases(path: Path) -> list[str]:
    seen: set[str] = set()
    for line in path.read_text(encoding="utf-8").splitlines():
        p = nfc_lower(line.split("\t", 1)[0])
        tokens = p.split()
        if MIN_NGRAM <= len(tokens) <= MAX_NGRAM:
            seen.add(" ".join(tokens))
    return sorted(seen)


def _init_worker(phrases: list[str], syllables: list[str], filter_bots: bool) -> None:
    global _phrases, _prefixes, _firsts, _syllables, _filter_bots
    # Đếm theo khoá chuẩn bất biến vị trí dấu để tự động gộp kiểu dấu cũ/mới khi đếm trên Wiki.
    canon_phrases = set()
    prefixes: set[str] = set()
    firsts: set[str] = set()
    for p in phrases:
        keys = [canonical_syllable_key(t) for t in p.split(" ")]
        ck = " ".join(keys)
        canon_phrases.add(ck)
        firsts.add(keys[0])
        for k in range(1, len(keys)):
            prefixes.add(" ".join(keys[:k]))
    _phrases = frozenset(canon_phrases)
    _prefixes = frozenset(prefixes)
    _firsts = frozenset(firsts)
    _syllables = frozenset(canonical_syllable_key(s) for s in syllables)
    _filter_bots = filter_bots


def count_row_group(task: tuple[str, int]) -> tuple[Counter, Counter, int, int, int]:
    import pyarrow.parquet as pq  # type: ignore

    path, group = task
    phrase_counts: Counter = Counter()
    syl_counts: Counter = Counter()
    total_tokens = 0
    articles_kept = 0
    articles_skipped = 0

    table = pq.ParquetFile(path).read_row_group(group, columns=["text"])
    for raw_text in table.column("text").to_pylist():
        text = clean_wiki_text(raw_text, filter_bots=_filter_bots)
        if text is None:
            articles_skipped += 1
            continue
        articles_kept += 1
        for run in token_runs(text):
            n = len(run)
            total_tokens += n
            ckeys = [canonical_syllable_key(t) for t in run]
            if _syllables:
                for ck in ckeys:
                    if ck in _syllables:
                        syl_counts[ck] += 1
            for i in range(n - 1):
                if ckeys[i] not in _firsts:
                    continue
                gram = ckeys[i]
                for j in range(i + 1, min(n, i + MAX_NGRAM)):
                    gram = gram + " " + ckeys[j]
                    if gram in _phrases:
                        phrase_counts[gram] += 1
                    if gram not in _prefixes:
                        break
    return phrase_counts, syl_counts, total_tokens, articles_kept, articles_skipped


def zipf_n(count: int, total: int) -> int:
    if count <= 0 or total <= 0:
        return FLOOR_N
    zipf = math.log10(count / total * 1e9)
    return max(FLOOR_N, int(round(zipf * 100)))


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--parquet-dir", type=Path, required=True, help="thư mục chứa train-*.parquet")
    ap.add_argument("--phrases", type=Path, default=REPO / "vkey/Resources/autocorrect-phrases.txt")
    ap.add_argument("--syllables", type=Path, default=REPO / "vkey/Resources/autocorrect-syllables.tsv")
    ap.add_argument("--update-syllables", action="store_true",
                    help="cứu âm tiết sàn 100 trong autocorrect-syllables.tsv bằng gộp dấu wordfreq + Wiki sạch (≥ Zipf 3.0, có dấu VN)")
    ap.add_argument("--syllables-only", action="store_true",
                    help="chỉ cập nhật autocorrect-syllables.tsv (không ghi đè --phrases)")
    ap.add_argument("--min-wiki-rescue-zipf", type=int, default=300,
                    help="ngưỡng Zipf×100 tối thiểu trên Wiki sạch để cứu âm tiết có dấu đang ở sàn 100 (mặc định 300)")
    ap.add_argument("--keep-bots", action="store_true", help="không lọc bài stub bot sinh học/thiên văn")
    ap.add_argument("--out", type=Path, default=None, help="mặc định ghi đè --phrases")
    ap.add_argument("--workers", type=int, default=max(1, (os.cpu_count() or 2) - 2))
    args = ap.parse_args(argv)
    out = args.out or args.phrases

    import pyarrow.parquet as pq  # type: ignore

    files = sorted(args.parquet_dir.glob("*.parquet"))
    if not files:
        sys.exit(f"không có *.parquet trong {args.parquet_dir}")
    phrases = [] if args.syllables_only else load_phrases(args.phrases)
    syl_rows: list[tuple[str, int]] = []
    if (args.update_syllables or args.syllables_only) and args.syllables.exists():
        for line in args.syllables.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            k, _, v = line.partition("\t")
            syl_rows.append((nfc_lower(k), int(v) if v.strip().isdigit() else FLOOR_N))
    tasks = [(str(f), g) for f in files for g in range(pq.ParquetFile(f).num_row_groups)]
    print(f"{len(phrases):,} cụm, {len(syl_rows):,} âm tiết, {len(files)} tệp, {len(tasks)} nhóm dòng", file=sys.stderr)

    phrase_counts: Counter = Counter()
    syl_counts: Counter = Counter()
    total_tokens = 0
    kept_docs = 0
    skipped_docs = 0
    init_args = (phrases, [s for s, _ in syl_rows], not args.keep_bots)
    with Pool(args.workers, initializer=_init_worker, initargs=init_args) as pool:
        for done, (pc, sc, tok, kd, sd) in enumerate(pool.imap_unordered(count_row_group, tasks, chunksize=4), 1):
            phrase_counts.update(pc)
            syl_counts.update(sc)
            total_tokens += tok
            kept_docs += kd
            skipped_docs += sd
            if done % 150 == 0:
                print(f"  {done}/{len(tasks)} (giữ {kept_docs:,} bài, lọc bot {skipped_docs:,})", file=sys.stderr)

    if not args.syllables_only:
        rows = []
        seen = 0
        for p in phrases:
            ck = " ".join(canonical_syllable_key(t) for t in p.split(" "))
            c = phrase_counts.get(ck, 0)
            if c > 0:
                seen += 1
            rows.append((p, zipf_n(c, total_tokens)))

        tmp = out.with_name(out.name + ".tmp")
        tmp.write_text("".join(f"{p}\t{n}\n" for p, n in rows), encoding="utf-8")
        tmp.replace(out)

        print(f"bài viết: giữ {kept_docs:,}, lọc bot {skipped_docs:,} | tổng token sạch: {total_tokens:,}")
        print(f"{out.name}: {len(rows):,} cụm ({seen:,} gặp ≥ 1 lần, {len(rows) - seen:,} sàn 100), {out.stat().st_size:,} byte")
        for n in range(MIN_NGRAM, MAX_NGRAM + 1):
            print(f"  {n} âm tiết: {sum(1 for p, _ in rows if p.count(' ') == n - 1):,}")
    else:
        print(f"bài viết: giữ {kept_docs:,}, lọc bot {skipped_docs:,} | tổng token sạch: {total_tokens:,}")

    if (args.update_syllables or args.syllables_only) and syl_rows:
        rescued_tone = 0
        rescued_wiki = 0
        updated_syls: list[tuple[str, int]] = []
        # 1. Giữ nguyên thang tần suất đời thường cân bằng của `wordfreq` (chỉ gộp max giữa biến
        #    thể dấu cũ/mới trong cùng `wordfreq`, vd `tuỵ` ← `tụy` 393, `hoà` ← `hòa` 579).
        #    Không ghi đè âm tiết đã có tần suất thực bằng Wikipedia (tránh thiên lệch quân sự
        #    của bách khoa toàn thư đẩy `quân` vượt `quan`).
        wf_canon_max: dict[str, int] = {}
        for s, f in syl_rows:
            ck = canonical_syllable_key(s)
            if f > wf_canon_max.get(ck, FLOOR_N):
                wf_canon_max[ck] = f
        # 2. Với âm tiết CÓ DẤU TIẾNG VIỆT vẫn bị sàn 100 ở cả hai kiểu dấu trong `wordfreq`,
        #    chỉ cứu bằng Wikipedia sạch khi đạt ngưỡng rõ rệt (>= min_wiki_rescue_zipf, tránh
        #    nâng các âm tiết phương ngữ/không dấu hiếm như `gioi`, `khoong` khỏi sàn 100).
        for s, old_f in syl_rows:
            ck = canonical_syllable_key(s)
            wf_f = max(old_f, wf_canon_max.get(ck, FLOOR_N))
            if wf_f > FLOOR_N:
                new_f = wf_f
                if old_f == FLOOR_N:
                    rescued_tone += 1
            elif not s.isascii():
                wiki_f = zipf_n(syl_counts.get(ck, 0), total_tokens)
                if wiki_f >= args.min_wiki_rescue_zipf:
                    new_f = wiki_f
                    rescued_wiki += 1
                else:
                    new_f = FLOOR_N
            else:
                new_f = FLOOR_N
            updated_syls.append((s, new_f))
        updated_syls.sort(key=lambda r: (-r[1], r[0]))
        stmp = args.syllables.with_name(args.syllables.name + ".tmp")
        stmp.write_text("".join(f"{s}\t{f}\n" for s, f in updated_syls), encoding="utf-8")
        stmp.replace(args.syllables)
        still_floor = sum(1 for _, f in updated_syls if f == FLOOR_N)
        print(
            f"{args.syllables.name}: cứu {rescued_tone:,} (gộp dấu wordfreq) + {rescued_wiki:,} (Wiki ≥ {args.min_wiki_rescue_zipf}) "
            f"= {rescued_tone + rescued_wiki:,} âm tiết khỏi sàn 100 (còn sàn {still_floor:,}/{len(updated_syls):,})"
        )

    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
