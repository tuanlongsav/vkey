#!/usr/bin/env python3
"""
Tools/mine_collocations.py — khai phá CỤM HAY ĐI VỚI NHAU (collocation) chất lượng cao
từ Wikipedia tiếng Việt (đã lọc bài bot stub) vào `vkey/Resources/autocorrect-phrases.txt`.

Thuật toán đa tầng (thay cho PMI trần ở v6.3):

  1. **Lọc bài bot Wikipedia (`wiki_common.clean_wiki_text`)**: loại >700k bài stub sinh học /
     thiên văn tự động và tiêu đề cuối bài (`Chú thích`, `Tham khảo`, `Liên kết ngoài`), loại
     tận gốc các cụm bot như `hoa trong`, `cánh cứng trong`, `bướm đêm trong`, `nhện trong`.
  2. **Lọc biên hư từ (`NO_START_FUNCTION_WORDS`, `NO_END_FUNCTION_WORDS`, rút từ
     `UD_Vietnamese-VTB`)** + **âm tiết dính (`bound_ratio`)**: không nhận cụm collocation mới
     mở đầu hay kết thúc bằng hư từ treo (`của`, `tại`, `từ`, `đến`, `trong`, `và`, `đã`…),
     không đụng tới mục từ chuẩn đã có trong từ điển.
  3. **Gắn kết nội bộ — NPMI + Dunning Log-Likelihood Ratio ($G^2$)**:
     - `NPMI >= --min-npmi` và `PMI >= --min-pmi` (khử thiên lệch cặp hiếm của PMI trần).
     - `G² >= --min-llr` (đảm bảo ý nghĩa thống kê vững trên bảng 2×2).
  4. **Độ tự do biên — Left/Right Branching Entropy ($H_L, H_R$) & Accessor Variety ($AV$)**:
     đo trực tiếp phân phối ngữ cảnh liền trái và liền phải của từng ứng viên trên ngữ liệu
     (lượt 3 trên tập ứng viên gọn); yêu cầu $\\min(H_L, H_R) \\ge$ `--min-entropy` và
     $\\min(AV_L, AV_R) \\ge$ `--min-av` — diệt triệt để mảnh cắt cụt (`quan đến`, `của công`,
     `cho mượn tại`, `anh trai của`).
  5. **Khử cụm lồng nhau — C-value (Frantzi et al.)**:
     loại các bigram chỉ tồn tại chủ yếu bên trong một cụm dài hơn (từ điển hoặc trigram đạt
     chuẩn) khi tỉ lệ lồng nhau `nested_ratio >= --max-nested-ratio`.

Chạy SAU `build_autocorrect_dict.py --phrases-only` và `count_phrase_freq.py`.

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

from wiki_common import (
    NO_END_FUNCTION_WORDS,
    NO_START_FUNCTION_WORDS,
    canonical_syllable_key,
    clean_wiki_text,
    nfc_lower,
    token_runs,
)

REPO = Path(__file__).resolve().parent.parent
FLOOR_N = 100
BOS = "<BOS>"
EOS = "<EOS>"

_syllables: frozenset[str] = frozenset()
_pairs: frozenset[str] = frozenset()
_cand_bi: frozenset[str] = frozenset()
_cand_tri: frozenset[str] = frozenset()
_filter_bots: bool = True


def _init(
    syllables: list[str],
    pairs: list[str],
    cand_bi: list[str],
    cand_tri: list[str],
    filter_bots: bool,
) -> None:
    global _syllables, _pairs, _cand_bi, _cand_tri, _filter_bots
    _syllables = frozenset(syllables)
    _pairs = frozenset(pairs)
    _cand_bi = frozenset(cand_bi)
    _cand_tri = frozenset(cand_tri)
    _filter_bots = filter_bots


def _texts(task: tuple[str, int]):
    import pyarrow.parquet as pq  # type: ignore

    path, group = task
    table = pq.ParquetFile(path).read_row_group(group, columns=["text"])
    for raw in table.column("text").to_pylist():
        cleaned = clean_wiki_text(raw, filter_bots=_filter_bots)
        if cleaned is not None:
            yield cleaned


def pass1(task: tuple[str, int]) -> tuple[Counter, Counter, int]:
    """Lượt 1: đếm âm tiết đơn và bigram trên văn bản Wikipedia sạch."""
    uni: Counter = Counter()
    bi: Counter = Counter()
    total = 0
    for text in _texts(task):
        for run in token_runs(text):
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
    """Lượt 2: đếm trigram mở rộng một từ ghép 2 âm tiết trong từ điển."""
    tri: Counter = Counter()
    for text in _texts(task):
        for run in token_runs(text):
            n = len(run)
            for i in range(n - 2):
                a, b, c = run[i], run[i + 1], run[i + 2]
                if a not in _syllables or c not in _syllables:
                    continue
                if (a + " " + b) in _pairs or (b + " " + c) in _pairs:
                    tri[a + " " + b + " " + c] += 1
    return tri


def pass3_boundary_entropy(task: tuple[str, int]) -> tuple[dict[str, Counter], dict[str, Counter]]:
    """Lượt 3: thu phân phối ngữ cảnh liền trái & liền phải cho tập ứng viên đã qua lọc gắn kết."""
    left_ctx: dict[str, Counter] = {}
    right_ctx: dict[str, Counter] = {}
    has_bi = bool(_cand_bi)
    has_tri = bool(_cand_tri)
    for text in _texts(task):
        for run in token_runs(text):
            n = len(run)
            if has_bi and n >= 2:
                for i in range(n - 1):
                    g = run[i] + " " + run[i + 1]
                    if g in _cand_bi:
                        l_tok = run[i - 1] if i > 0 else BOS
                        r_tok = run[i + 2] if i + 2 < n else EOS
                        lc = left_ctx.get(g)
                        if lc is None:
                            left_ctx[g] = Counter({l_tok: 1})
                        else:
                            lc[l_tok] += 1
                        rc = right_ctx.get(g)
                        if rc is None:
                            right_ctx[g] = Counter({r_tok: 1})
                        else:
                            rc[r_tok] += 1
            if has_tri and n >= 3:
                for i in range(n - 2):
                    g = run[i] + " " + run[i + 1] + " " + run[i + 2]
                    if g in _cand_tri:
                        l_tok = run[i - 1] if i > 0 else BOS
                        r_tok = run[i + 3] if i + 3 < n else EOS
                        lc = left_ctx.get(g)
                        if lc is None:
                            left_ctx[g] = Counter({l_tok: 1})
                        else:
                            lc[l_tok] += 1
                        rc = right_ctx.get(g)
                        if rc is None:
                            right_ctx[g] = Counter({r_tok: 1})
                        else:
                            rc[r_tok] += 1
    return left_ctx, right_ctx


def zipf_n(count: int, total: int) -> int:
    if count <= 0 or total <= 0:
        return FLOOR_N
    return max(FLOOR_N, int(round(math.log10(count / total * 1e9) * 100)))


def pmi(joint: int, left: int, right: int, total: int) -> float:
    return math.log2((joint * total) / (left * right))


def npmi(joint: int, left: int, right: int, total: int) -> float:
    denom = -math.log2(joint / total)
    if denom <= 0:
        return 0.0
    return pmi(joint, left, right, total) / denom


def _xlogx(x: float) -> float:
    return x * math.log(x) if x > 0 else 0.0


def llr_g2(joint: int, left: int, right: int, total: int) -> float:
    """Dunning (1993) Log-Likelihood Ratio G² trên bảng 2×2."""
    k11 = float(joint)
    k12 = float(max(0, left - joint))
    k21 = float(max(0, right - joint))
    k22 = float(max(0, total - left - right + joint))
    n = k11 + k12 + k21 + k22
    if n <= 0:
        return 0.0
    r1, r2 = k11 + k12, k21 + k22
    c1, c2 = k11 + k21, k12 + k22
    g2 = 2.0 * (
        _xlogx(k11) + _xlogx(k12) + _xlogx(k21) + _xlogx(k22)
        - _xlogx(r1) - _xlogx(r2) - _xlogx(c1) - _xlogx(c2)
        + _xlogx(n)
    )
    return max(0.0, g2)


def shannon_entropy(counter: Counter) -> float:
    total = sum(counter.values())
    if total <= 0:
        return 0.0
    ent = 0.0
    for c in counter.values():
        p = c / total
        ent -= p * math.log2(p)
    return ent


def run_pool(fn, tasks, workers, init_args):
    with Pool(workers, initializer=_init, initargs=init_args) as pool:
        for done, result in enumerate(pool.imap_unordered(fn, tasks, chunksize=4), 1):
            if done % 200 == 0:
                print(f"  {done}/{len(tasks)}", file=sys.stderr)
            yield result


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--parquet-dir", type=Path, required=True)
    ap.add_argument("--phrases", type=Path, default=REPO / "vkey/Resources/autocorrect-phrases.txt")
    ap.add_argument("--syllables", type=Path, default=REPO / "vkey/Resources/autocorrect-syllables.tsv")
    ap.add_argument("--out", type=Path, default=None, help="mặc định ghi đè --phrases")
    ap.add_argument("--min-bigram", type=int, default=350)
    ap.add_argument("--min-pmi", type=float, default=3.5)
    ap.add_argument("--min-npmi", type=float, default=0.26)
    ap.add_argument("--min-llr", type=float, default=120.0)
    ap.add_argument("--min-trigram", type=int, default=200)
    ap.add_argument("--min-pmi-trigram", type=float, default=3.5)
    ap.add_argument("--min-npmi-trigram", type=float, default=0.22)
    ap.add_argument("--min-entropy", type=float, default=1.5,
                    help="ngưỡng tối thiểu cho min(H_left, H_right) tính theo bit")
    ap.add_argument("--min-av", type=int, default=5,
                    help="ngưỡng tối thiểu cho min(AV_left, AV_right) (số ngữ cảnh khác nhau mỗi phía)")
    ap.add_argument("--bound-ratio", type=float, default=0.5)
    ap.add_argument("--max-nested-ratio", type=float, default=0.65,
                    help="C-value: loại bigram nếu ≥ tỉ lệ này bị bao trong một cụm dài hơn")
    ap.add_argument("--keep-bots", action="store_true", help="không lọc bài bot Wikipedia")
    ap.add_argument("--dump", type=Path, default=None, help="ghi danh sách cụm thêm kèm chỉ số để soát")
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
        existing[nfc_lower(key)] = int(n) if n.strip().isdigit() else FLOOR_N
    existing_canon = {
        " ".join(canonical_syllable_key(t) for t in p.split(" "))
        for p in existing
    }

    syllables = []
    for line in args.syllables.read_text(encoding="utf-8").splitlines():
        key, _, n = line.partition("\t")
        if n.strip().isdigit() and int(n) > FLOOR_N:
            syllables.append(nfc_lower(key))
    print(f"{len(existing):,} cụm nền từ điển, {len(syllables):,} âm tiết có tần suất thực", file=sys.stderr)

    # --- Lượt 1: đếm âm tiết đơn + bigram trên Wikipedia sạch ---
    uni: Counter = Counter()
    bi: Counter = Counter()
    total = 0
    for u, b, t in run_pool(pass1, tasks, args.workers, (syllables, [], [], [], not args.keep_bots)):
        uni.update(u)
        bi.update(b)
        total += t
    print(f"tổng token sạch {total:,}, {len(bi):,} bigram khác nhau", file=sys.stderr)

    # Âm tiết dính: tỉ lệ số lần là đuôi (`tail`) / đầu (`head`) của một từ ghép 2 âm tiết chuẩn.
    dict2 = [p.split(" ") for p in existing if p.count(" ") == 1]
    tail: Counter = Counter()
    head: Counter = Counter()
    for x, y in dict2:
        c = bi.get(x + " " + y, 0)
        tail[y] += c
        head[x] += c

    def bound_tail(s: str) -> bool:
        return uni[s] > 0 and tail[s] / uni[s] >= args.bound_ratio

    def bound_head(s: str) -> bool:
        return uni[s] > 0 and head[s] / uni[s] >= args.bound_ratio

    # Ứng viên bigram qua cổng gắn kết nội bộ (NPMI + PMI + LLR) & cổng biên hư từ.
    bi_cands: dict[str, tuple[int, float, float, float]] = {}
    for gram, c in bi.items():
        if c < args.min_bigram or gram in existing:
            continue
        if " ".join(canonical_syllable_key(t) for t in gram.split(" ")) in existing_canon:
            continue
        a, b = gram.split(" ")
        if a in NO_START_FUNCTION_WORDS or b in NO_END_FUNCTION_WORDS:
            continue
        if bound_tail(a) or bound_head(b):
            continue
        p_score = pmi(c, uni[a], uni[b], total)
        np_score = npmi(c, uni[a], uni[b], total)
        g2 = llr_g2(c, uni[a], uni[b], total)
        if p_score >= args.min_pmi and np_score >= args.min_npmi and g2 >= args.min_llr:
            bi_cands[gram] = (c, p_score, np_score, g2)
    print(f"ứng viên bigram sau NPMI+LLR+biên hư từ: {len(bi_cands):,}", file=sys.stderr)

    # --- Lượt 2: trigram mở rộng từ ghép 2 âm tiết ---
    pairs = sorted(" ".join(p) for p in dict2)
    pair_set = set(pairs)
    tri: Counter = Counter()
    for t in run_pool(pass2, tasks, args.workers, (syllables, pairs, [], [], not args.keep_bots)):
        tri.update(t)

    tri_cands: dict[str, tuple[int, float, float, float]] = {}
    for gram, c in tri.items():
        if c < args.min_trigram or gram in existing:
            continue
        if " ".join(canonical_syllable_key(t) for t in gram.split(" ")) in existing_canon:
            continue
        a, b, z = gram.split(" ")
        if a in NO_START_FUNCTION_WORDS or z in NO_END_FUNCTION_WORDS:
            continue
        best: tuple[float, float, float] | None = None
        if (a + " " + b) in pair_set and not bound_head(z):
            cab = bi.get(a + " " + b, 0)
            if cab > 0 and uni[z] > 0:
                ps = pmi(c, cab, uni[z], total)
                nps = npmi(c, cab, uni[z], total)
                g2 = llr_g2(c, cab, uni[z], total)
                best = (ps, nps, g2)
        if (b + " " + z) in pair_set and not bound_tail(a):
            cbz = bi.get(b + " " + z, 0)
            if cbz > 0 and uni[a] > 0:
                ps = pmi(c, uni[a], cbz, total)
                nps = npmi(c, uni[a], cbz, total)
                g2 = llr_g2(c, uni[a], cbz, total)
                if best is None or nps > best[1]:
                    best = (ps, nps, g2)
        if best is not None:
            ps, nps, g2 = best
            if ps >= args.min_pmi_trigram and nps >= args.min_npmi_trigram and g2 >= args.min_llr:
                tri_cands[gram] = (c, ps, nps, g2)
    print(f"ứng viên trigram sau NPMI+LLR+biên hư từ: {len(tri_cands):,}", file=sys.stderr)

    # --- Lượt 3: Left/Right Branching Entropy & Accessor Variety ---
    left_all: dict[str, Counter] = {}
    right_all: dict[str, Counter] = {}
    init3 = (syllables, [], sorted(bi_cands.keys()), sorted(tri_cands.keys()), not args.keep_bots)
    for lc_part, rc_part in run_pool(pass3_boundary_entropy, tasks, args.workers, init3):
        for g, ctr in lc_part.items():
            dst = left_all.get(g)
            if dst is None:
                left_all[g] = ctr
            else:
                dst.update(ctr)
        for g, ctr in rc_part.items():
            dst = right_all.get(g)
            if dst is None:
                right_all[g] = ctr
            else:
                dst.update(ctr)

    def passes_boundary(gram: str) -> tuple[bool, float, float, int, int]:
        lc = left_all.get(gram)
        rc = right_all.get(gram)
        if not lc or not rc:
            return False, 0.0, 0.0, 0, 0
        hl = shannon_entropy(lc)
        hr = shannon_entropy(rc)
        avl = len(lc)
        avr = len(rc)
        ok = min(hl, hr) >= args.min_entropy and min(avl, avr) >= args.min_av
        return ok, hl, hr, avl, avr

    surv_tri: dict[str, tuple[int, float, float, float, float, float]] = {}
    dropped_tri_ent = 0
    for gram, (c, ps, nps, g2) in tri_cands.items():
        ok, hl, hr, _, _ = passes_boundary(gram)
        if ok:
            surv_tri[gram] = (c, ps, nps, g2, hl, hr)
        else:
            dropped_tri_ent += 1

    # C-value: tập các cụm 3 âm tiết chứa bigram con (gồm cả từ điển lẫn trigram sống sót).
    super_counts_by_bi: dict[str, list[int]] = {}
    for tg, tc in tri.items():
        if tg in existing or tg in surv_tri:
            a, b, z = tg.split(" ")
            super_counts_by_bi.setdefault(a + " " + b, []).append(tc)
            super_counts_by_bi.setdefault(b + " " + z, []).append(tc)

    surv_bi: dict[str, tuple[int, float, float, float, float, float]] = {}
    dropped_bi_ent = 0
    dropped_bi_cval = 0
    for gram, (c, ps, nps, g2) in bi_cands.items():
        ok, hl, hr, _, _ = passes_boundary(gram)
        if not ok:
            dropped_bi_ent += 1
            continue
        supers = super_counts_by_bi.get(gram)
        if supers:
            max_super = max(supers)
            if max_super / c >= args.max_nested_ratio:
                dropped_bi_cval += 1
                continue
            mean_super = sum(supers) / len(supers)
            # C-value = log2(2) * (c - mean_super) = c - mean_super
            if c - mean_super < args.min_bigram * 0.5:
                dropped_bi_cval += 1
                continue
        surv_bi[gram] = (c, ps, nps, g2, hl, hr)

    # Khử trùng khoá dấu cũ/mới giữa các collocation mới thêm (giữ biến thể đếm cao hơn).
    added_raw: dict[str, tuple[int, float, float, float, float, float]] = {}
    added_raw.update(surv_bi)
    added_raw.update(surv_tri)
    best_by_canon: dict[str, tuple[str, tuple[int, float, float, float, float, float]]] = {}
    for gram, metrics in added_raw.items():
        ck = " ".join(canonical_syllable_key(t) for t in gram.split(" "))
        prev = best_by_canon.get(ck)
        if prev is None or metrics[0] > prev[1][0] or (metrics[0] == prev[1][0] and gram < prev[0]):
            best_by_canon[ck] = (gram, metrics)
    added = {gram: metrics for gram, metrics in best_by_canon.values()}

    print(
        f"lọc Entropy/AV: bỏ {dropped_bi_ent:,} bigram, {dropped_tri_ent:,} trigram | "
        f"lọc C-value lồng nhau: bỏ {dropped_bi_cval:,} bigram",
        file=sys.stderr,
    )
    print(f"thêm {len(surv_bi):,} bigram, {len(surv_tri):,} trigram (tổng +{len(added):,})")

    if args.dump:
        args.dump.write_text(
            "gram\tcount\tpmi\tnpmi\tllr\th_left\th_right\n"
            + "".join(
                f"{g}\t{c}\t{ps:.2f}\t{nps:.3f}\t{g2:.1f}\t{hl:.2f}\t{hr:.2f}\n"
                for g, (c, ps, nps, g2, hl, hr) in sorted(added.items(), key=lambda kv: -kv[1][0])
            ),
            encoding="utf-8",
        )

    if args.dry_run:
        return 0

    merged = dict(existing)
    for gram, (c, *_) in added.items():
        merged[gram] = zipf_n(c, total)
    tmp = out.with_name(out.name + ".tmp")
    tmp.write_text("".join(f"{p}\t{n}\n" for p, n in sorted(merged.items())), encoding="utf-8")
    tmp.replace(out)
    print(f"{out.name}: {len(merged):,} cụm, {out.stat().st_size:,} byte")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
