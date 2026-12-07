#!/usr/bin/env python3
"""
Tools/audit_lexicon.py — chuẩn hoá lexicon-update.json sau khi merge thô từ
nguồn ngoài (vd undertheseanlp/dictionary). Loại bỏ noise có thể gây sai
spell-check / typo correction.

Rules (giữ conservative):

  1. Loại HOÀN TOÀN entry single-char (a, b, c, à, á, ...). Chữ cái độc lập
     KHÔNG phải syllable; nếu để lại, engine sẽ nhận "I" là VN word → mọi
     thứ break.

  2. Với entry NEW (không có trong baseline curated 7184):
     - Phải chứa ít nhất 1 ký tự diacritic VN (à/á/ạ/ả/ã, ă, â, đ, ê,
       ơ, ư, ...) HOẶC
     - Phải có shape syllable VN rõ rệt (vd "ng"-prefix consonant cluster)
     Khác → loại (likely English/Latin loanword không phổ thông trong VN).

  3. Baseline curated 7184 (snapshot từ commit 1.6.0): giữ NGUYÊN — đã
     được audit thủ công + maintainer trusted.

     (Whitelist Tier C, tập ký tự diacritic và cluster phụ âm đầu nằm ở
     Tools/lexicon_common.py — dùng chung với merge_underthesea_deep.py.
     Trước đây mỗi file giữ một bản sao, đồng bộ bằng comment nhờ người.)

  4. (v4.20 + 6.4) Loại entry BẤT KHẢ VỀ NGỮ ÂM / KÝ TỰ NGOÀI BẢNG CHỮ CÁI VN,
     kể cả khi nằm trong baseline — đây là quy luật tuyệt đối nên không có
     ngoại lệ nào để miễn trừ:
     - Ký tự ngoài bảng chữ cái tiếng Việt (`lŏàn` chứa U+014F `ŏ`).
     - Nhiều hơn 1 dấu thanh trong một âm tiết (lỗi encode/OCR: "gĩữ",
       "lưỡì", "ngườì").
     - Thanh nhập: âm tiết kết bằng p/t/c/ch/k chỉ nhận sắc hoặc nặng
       ("khảch", "thuổc", "ỏc" là bất khả).
     - "ă" đứng trước nguyên âm khác — không có vần ăi/ăo/ău/ăy.
     - Vần "ươ" mở, không âm cuối và không nguyên âm thứ ba ("ngườ");
       vần mở đúng là "uơ" với u trơn (huơ, thuở).
     - Vần "uơ"/"ưo" kín có âm cuối hoặc nguyên âm thứ ba ("đuờng", "truờng",
       "thuơng", "thưọng" — thiếu một móc).
     - Hai nguyên âm liền nhau cùng chữ cái gốc ("hìinh", "sìi", "sẽê",
       "côống") trừ đúng hai vần hợp lệ `ưu` và `oo+ng/c`.
     - Hai nguyên âm biến đổi khác nhau trong cùng vần ("thôể", "âớu") trừ `ươ`
       và `nêông`.
     - Lỗi OCR rõ rệt đã xác minh (`OCR_TYPO_DENYLIST`).

  5. (v6.4) Loại từ ASCII lọt gói không nằm trong `vkey/Resources/syllables.txt`
     chuẩn và không nằm trong `TIER_C_ASCII_LOANWORDS` (`axit`, `clo`, `kali`,
     `nitrat`, `oxy`):
     - Nếu trùng từ điển tiếng Anh (`english[]` / `en_vn_mapping`) → loại
       (`acid`, `alpha`, `beta`, `chat`, `chip`, `chocolate`, `diesel`,
       `internet`, `ion`, `logic`, `radio`, `trust`, `video`…).
     - Nếu không tách được thành một âm tiết tiếng Việt đơn hợp lệ (đa âm tiết
       ngoại lai, viết tắt không nguyên âm, chứa f/j/w/z: `trackpad`,
       `transistor`, `chlorate`, `chxhcnvn`…) → loại.

Output: ghi đè lexicon-update.json với:
  - vietnamese[] đã cleaned + sort
  - version bumped +1
  - _meta.cleanup ghi nhận audit pass

Usage:
    python3 Tools/audit_lexicon.py \\
        --in lexicon-update.json \\
        --baseline-ref ac456f9 \\
        --out lexicon-update.json

License: GPL-3.0
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
import unicodedata
from datetime import datetime, timezone
from pathlib import Path

from lexicon_common import (
    TIER_C_ASCII_LOANWORDS,
    VN_DIACRITIC_CHARS,
    VN_INITIAL_CLUSTERS,
    atomic_write_json,
    build_blocklist,
    collides_with_vietnamese,
)

# 1.7.1 + 6.4: 44 single-char VN syllables CÓ DẤU dùng được độc lập hoặc trong từ láy/ghép
# (42 chữ trong `vkey/Resources/syllables.txt` chuẩn + `ề`, `ệ` trong `ề à`, `ồ ề`, `ộ ệ`).
# Loại 22 ký tự mức sàn không dùng độc lập (`ă`, `â`, `ấ`, `ắ`, `ỵ`…) và vẫn loại hoàn toàn ASCII a-z.
VIETNAMESE_SINGLE_CHAR_SYLLABLES: set[str] = {
    "à", "á", "ả", "ã", "ạ",
    "è", "é", "ẹ",
    "ê", "ế", "ề", "ệ",
    "ì", "í", "ỉ", "ĩ", "ị",
    "ò", "ó", "ỏ", "ọ",
    "ô", "ố", "ồ", "ổ", "ộ",
    "ơ", "ớ", "ờ", "ở", "ợ",
    "ù", "ú", "ủ", "ụ",
    "ư", "ứ", "ừ", "ử", "ự",
    "ỳ", "ý", "ỷ", "ỹ",
}

# Lỗi OCR/gõ hỏng rõ rệt lọt từ từ điển nguồn (không thể là âm tiết tiếng Việt),
# gồm cả 3 âm tiết đóng âm tắc thiếu thanh (`biêt`, `lâp`, `têt` — giữ các địa danh/từ mượn
# Tây Nguyên & vật lý như `đăk`, `lăk`, `kiôt`, `điot`).
OCR_TYPO_DENYLIST: set[str] = {
    "aỏi", "aỏn", "biêt", "gièy", "goục", "gỵa", "iý", "kủo", "lâp", "miẻo", "tiẻn", "têt",
}

# 15 từ khoa học/công nghệ tiếng Anh sạch trước đây bị xếp nhầm vào `vietnamese[]`:
# khi audit loại chúng khỏi `vietnamese[]`, đảm bảo chúng có mặt ở `english[]` (nếu không
# va chạm Telex và chưa nằm trong `en_vn_mapping`) để pipeline hoàn toàn tái lập được.
MOVED_TO_ENGLISH: tuple[str, ...] = (
    "cassette", "celsius", "cholesterol", "fahrenheit", "gigabit", "gigabyte",
    "photocopy", "photon", "quark", "quart", "quota",
    "trackpad", "trackpoint", "transistor", "trumpet",
)

NON_VN_LATIN_LETTERS: set[str] = set("fjwz")
MODIFIED_VN_VOWELS: set[str] = set("ăâêôơư")
VN_ALPHABET: set[str] = set("abcdefghijklmnopqrstuvwxyz") | VN_DIACRITIC_CHARS

# --- Rule 4: ngữ âm bất khả (phản chiếu TiengVietValidator.swift) ---

TONE_COMBINING = {0x0301, 0x0300, 0x0309, 0x0303, 0x0323}  # sắc huyền hỏi ngã nặng
TONE_NAMES = {0x0301: "sac", 0x0300: "huyen", 0x0309: "hoi",
              0x0303: "nga", 0x0323: "nang"}
STOP_FINALS = {"c", "ch", "p", "t", "k"}       # TiengVietValidator.PhuAmCuoiTac
TONES_BANNED_WITH_STOP = {"huyen", "hoi", "nga"}  # ThanhKhongDiVoiAmTac
FINAL_CLUSTERS = ["ngh", "ng", "nh", "ch", "c", "m", "n", "p", "t", "k"]
INITIAL_CLUSTERS = ["ngh", "ng", "nh", "ph", "th", "tr", "ch", "gh", "gi",
                    "kh", "qu", "kr", "b", "c", "d", "đ", "g", "h", "k", "l",
                    "m", "n", "p", "q", "r", "s", "t", "v", "x"]
VN_VOWELS = set("aăâeêioôơuưy")


def _split_syllable(word: str) -> tuple[str, str, str, str | None]:
    """Tách âm tiết thành (phụ âm đầu, vần, phụ âm cuối, tên dấu thanh)."""
    decomposed = unicodedata.normalize("NFD", word)
    tone = None
    base_chars = []
    for ch in decomposed:
        cp = ord(ch)
        if cp in TONE_COMBINING:
            tone = TONE_NAMES[cp]
        else:
            base_chars.append(ch)
    base = unicodedata.normalize("NFC", "".join(base_chars))

    rest = base
    initial = ""
    for cluster in INITIAL_CLUSTERS:
        if rest.startswith(cluster) and len(rest) > len(cluster):
            # `gi` và `qu` chỉ tách làm phụ âm đầu ghép khi sau chúng còn nguyên âm (`giá`, `qua`);
            # nếu theo sau là phụ âm (`gìn`, `gích`, `qun`) thì `i`/`u` là nguyên âm chính.
            if cluster in ("gi", "qu") and rest[len(cluster)] not in VN_VOWELS:
                continue
            initial, rest = cluster, rest[len(cluster):]
            break
    final = ""
    for cluster in FINAL_CLUSTERS:
        if rest.endswith(cluster) and len(rest) > len(cluster):
            final, rest = cluster, rest[: -len(cluster)]
            break
    return initial, rest, final, tone


def _base_letter(ch: str) -> str:
    return unicodedata.normalize("NFD", ch)[0]


def phonotactic_violations(word: str) -> list[str]:
    """Các luật ngữ âm tuyệt đối mà `word` vi phạm (rỗng = không kết luận)."""
    found: list[str] = []

    if any(ch not in VN_ALPHABET for ch in word):
        found.append("non_vn_unicode")

    if sum(1 for ch in unicodedata.normalize("NFD", word)
           if ord(ch) in TONE_COMBINING) > 1:
        found.append("multi_tone")

    _, rime, final, tone = _split_syllable(word)
    # Không tách được thành vần thuần nguyên âm ⇒ không dám kết luận (loanword,
    # tên riêng, cụm lạ). Im lặng an toàn hơn xoá nhầm.
    if not rime or any(ch not in VN_VOWELS for ch in rime):
        return found

    if final in STOP_FINALS and tone in TONES_BANNED_WITH_STOP:
        found.append("checked_tone")
    if "ă" in rime and rime.index("ă") + 1 < len(rime):
        found.append("breve_before_vowel")
    if rime == "ươ" and not final:
        found.append("open_uo")
    # Vần `uơ` / `ưo` kín (có âm cuối hoặc nguyên âm thứ 3) là lỗi thiếu một móc:
    # tiếng Việt chỉ có `uơ` mở (`huơ`, `thuở`), còn đóng vần bắt buộc `ươ` (`đường`, `thương`).
    if ("uơ" in rime or "ưo" in rime) and (final or len(rime) > 2):
        found.append("closed_unbalanced_uo")
    # Hai nguyên âm liền nhau cùng chữ cái gốc (`ii`, `êê`, `eê`, `ôô`, `oô`), trừ đúng hai
    # vần hợp lệ của tiếng Việt là `ưu` (`cứu`, `lưu`) và `oo` đi với `ng/c` (`boong`, `xoong`).
    bases = [_base_letter(ch) for ch in rime]
    for i in range(len(bases) - 1):
        if bases[i] == bases[i + 1]:
            pair = rime[i : i + 2]
            if pair == "ưu" or (pair == "oo" and final in ("ng", "c")):
                continue
            found.append("repeated_vowel_base")
            break
    # Hai nguyên âm mang mũ/móc/trăng khác nhau trong cùng một vần trừ `ươ` (`thôể`, `âớu`).
    mods = [ch for ch in rime if ch in MODIFIED_VN_VOWELS]
    if len(mods) >= 2 and "ươ" not in rime and word != "nêông":
        found.append("double_modified_vowel")
    return found


def invalid_tone_position(word: str) -> str | None:
    """Trả về mã lỗi nếu dấu thanh đặt vào nguyên âm bất khả ở CẢ kiểu dấu cũ lẫn mới
    (vd `gịa`, `ngóeo`, `ngươí`, `rià`, `sóoc`, `tơì`, `tươì`). `None` nếu hợp lệ hoặc
    không tách được vần thuần nguyên âm."""
    init, rime, final, tone = _split_syllable(word)
    if tone is None or not rime or any(ch not in VN_VOWELS for ch in rime):
        return None
    chars = list(unicodedata.normalize("NFC", word))
    t_pos = None
    for i, ch in enumerate(chars):
        if any(ord(c) in TONE_COMBINING for c in unicodedata.normalize("NFD", ch)):
            t_pos = i
            break
    if t_pos is None:
        return None
    idx = t_pos - len(init)
    if idx < 0:
        return f"tone_in_initial({init})"
    if idx >= len(rime):
        return "tone_in_final"
    if len(rime) == 3:
        expected = 2 if rime == "uyê" else 1
        if idx != expected:
            return f"triphthong_tone_idx_{idx}({rime})"
    elif len(rime) == 2:
        if final:
            if idx != 1:
                return f"closed_diphthong_tone_idx_{idx}({rime}+{final})"
        else:
            if rime in ("oa", "oe", "uy"):
                return None  # cả kiểu cũ (0) và kiểu mới (1) đều hợp lệ
            if rime in ("uơ", "uê", "iê", "yê", "uô"):
                if idx != 1:
                    return f"modified_diphthong_tone_idx_{idx}({rime})"
            elif rime in (
                "ai", "ao", "au", "ay", "eo", "êu", "ia", "iu", "oi", "ôi", "ơi",
                "ua", "ui", "ưa", "ưi", "ưu", "âu", "ây",
            ):
                if idx != 0:
                    return f"open_diphthong_tone_idx_{idx}({rime})"
    return None


def is_valid_single_syllable_shape(word: str) -> bool:
    """True nếu `word` tách được thành một âm tiết đơn (vần thuần nguyên âm, không chứa f/j/w/z)."""
    if any(c in NON_VN_LATIN_LETTERS for c in word):
        return False
    _, rime, _, _ = _split_syllable(word)
    return bool(rime) and all(ch in VN_VOWELS for ch in rime)


def has_vn_diacritic(word: str) -> bool:
    return any(c in VN_DIACRITIC_CHARS for c in word.lower())


def has_vn_initial_cluster(word: str) -> bool:
    low = word.lower()
    for cluster in VN_INITIAL_CLUSTERS:
        if low.startswith(cluster) and len(low) > len(cluster):
            return True
    return False


def load_baseline(ref: str, repo_root: Path) -> set[str]:
    """Read lexicon-update.json from a git ref, returning the vietnamese[] set."""
    res = subprocess.run(
        ["git", "-C", str(repo_root), "show", f"{ref}:lexicon-update.json"],
        capture_output=True, text=True, check=True,
    )
    pkg = json.loads(res.stdout)
    return set(pkg.get("vietnamese") or [])


def load_curated_syllables(path: Path) -> set[str]:
    if not path.exists():
        return set()
    return {
        unicodedata.normalize("NFC", line.strip().lower())
        for line in path.read_text(encoding="utf-8").splitlines()
        if line.strip()
    }


def audit(
    raw: set[str],
    baseline: set[str],
    english_words: set[str] | None = None,
    curated_syllables: set[str] | None = None,
) -> tuple[set[str], dict]:
    final: set[str] = set()
    dropped_single: list[str] = []
    dropped_no_vn_markers: list[str] = []
    dropped_phonotactic: list[tuple[str, str]] = []
    dropped_english_leak: list[str] = []
    dropped_non_vn_ascii: list[str] = []
    kept_from_baseline = 0
    kept_new = 0
    en_set = english_words or set()
    curated = curated_syllables or set()

    kept_single_vn = 0
    for w in raw:
        word = unicodedata.normalize("NFC", w.strip().lower())
        if not word:
            continue
        # Chỉ giữ đúng 44 nguyên âm đơn có dấu (42 từ `syllables.txt` + `ề`, `ệ`); loại ASCII đơn
        # và 22 chữ 1 ký tự mức sàn không dùng độc lập (`ă`, `â`, `ấ`, `ắ`, `ỵ`…).
        if len(word) == 1 and word in VIETNAMESE_SINGLE_CHAR_SYLLABLES:
            final.add(word)
            kept_single_vn += 1
            continue
        if len(word) == 1:
            dropped_single.append(word)
            continue
        # Rule 4 chạy TRƯỚC ngoại lệ baseline: bất khả về ngữ âm / lỗi OCR rõ rệt thì không có
        # nguồn nào đủ thẩm quyền để giữ lại.
        pv = phonotactic_violations(word)
        if pv:
            dropped_phonotactic.append((word, ",".join(pv)))
            continue
        if word in OCR_TYPO_DENYLIST:
            dropped_phonotactic.append((word, "ocr_typo"))
            continue
        # Loại lỗi đặt dấu thanh bất khả (`gịa`, `ngóeo`, `ngươí`, `rià`, `sóoc`, `tơì`, `tươì`)
        # đối với mục ngoài `syllables.txt` chuẩn (giữ `syllables.txt` bất biến cho TypingGoldenTests).
        if word not in curated:
            tone_err = invalid_tone_position(word)
            if tone_err:
                dropped_phonotactic.append((word, tone_err))
                continue
        # Rule 5 (6.4): từ ASCII KHÔNG nằm trong `syllables.txt` chuẩn và KHÔNG phải loanword
        # Việt hoá (`TIER_C_ASCII_LOANWORDS`):
        # - nếu có trong từ điển tiếng Anh (`english[]` / `en_vn_mapping`) → loại (`trust`,
        #   `chat`, `chip`, `chocolate`, `internet`, `video`, `acid`…);
        # - nếu không tách được thành một âm tiết tiếng Việt đơn (đa âm tiết, viết tắt không
        #   nguyên âm, chứa f/j/w/z: `trackpad`, `transistor`, `chlorate`, `chxhcnvn`…) → loại.
        if word.isascii() and word not in curated and word not in TIER_C_ASCII_LOANWORDS:
            if word in en_set:
                dropped_english_leak.append(word)
                continue
            if not is_valid_single_syllable_shape(word):
                dropped_non_vn_ascii.append(word)
                continue
        if word in baseline:
            final.add(word)
            kept_from_baseline += 1
            continue
        if has_vn_diacritic(word) or (has_vn_initial_cluster(word) and is_valid_single_syllable_shape(word)):
            final.add(word)
            kept_new += 1
        elif word in TIER_C_ASCII_LOANWORDS:
            final.add(word)
            kept_new += 1
        else:
            dropped_no_vn_markers.append(word)

    # Đảm bảo 44 single-char VN syllables chuẩn có mặt đầy đủ.
    injected_single_vn = 0
    for ch in VIETNAMESE_SINGLE_CHAR_SYLLABLES:
        if ch not in final:
            final.add(ch)
            injected_single_vn += 1

    # Đảm bảo loanword Việt hoá (`axit`, `clo`, `kali`, `nitrat`, `oxy`) có mặt.
    injected_tier_c = 0
    for w in TIER_C_ASCII_LOANWORDS:
        if w not in final:
            final.add(w)
            injected_tier_c += 1

    return final, {
        "before": len(raw),
        "after": len(final),
        "dropped_total": (
            len(dropped_single) + len(dropped_no_vn_markers)
            + len(dropped_phonotactic) + len(dropped_english_leak)
            + len(dropped_non_vn_ascii)
        ),
        "dropped_single_char": len(dropped_single),
        "kept_single_char_vn": kept_single_vn,
        "injected_single_char_vn": injected_single_vn,
        "dropped_no_vn_markers": len(dropped_no_vn_markers),
        "dropped_phonotactic": len(dropped_phonotactic),
        "dropped_english_leak": len(dropped_english_leak),
        "dropped_non_vn_ascii": len(dropped_non_vn_ascii),
        "kept_from_baseline": kept_from_baseline,
        "kept_new": kept_new,
        "dropped_single_sample": sorted(dropped_single)[:30],
        "dropped_english_leak_all": sorted(dropped_english_leak),
        "dropped_non_vn_ascii_all": sorted(dropped_non_vn_ascii),
        "dropped_no_vn_sample": sorted(dropped_no_vn_markers)[:30],
        "dropped_phonotactic_all": sorted(dropped_phonotactic),
    }


def main(argv: list[str]) -> int:
    p = argparse.ArgumentParser(
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    p.add_argument("--in", dest="in_path", type=Path,
                   default=Path("lexicon-update.json"),
                   help="Input lexicon-update.json (default: ./lexicon-update.json)")
    p.add_argument("--out", dest="out_path", type=Path,
                   default=Path("lexicon-update.json"),
                   help="Output path (default: same as --in for in-place)")
    p.add_argument("--baseline-ref", default="ac456f9",
                   help="Git ref of curated baseline (default: ac456f9 = v1.6.0)")
    p.add_argument("--repo-root", type=Path, default=Path("."),
                   help="Git repo root for baseline lookup")
    p.add_argument("--syllables", type=Path, default=Path("vkey/Resources/syllables.txt"),
                   help="Curated Vietnamese syllables baseline (default: vkey/Resources/syllables.txt)")
    p.add_argument("--no-bump", action="store_true",
                   help="Do not increment pkg['version'] (useful when iterating on an unreleased package)")
    p.add_argument("--sync-resources", action="store_true",
                   help="Prune vkey/Resources/autocorrect-{syllables.tsv,phrases.txt} and sync english-common.txt")
    p.add_argument("--dry-run", action="store_true",
                   help="Print stats only, don't write")
    args = p.parse_args(argv)

    if not args.in_path.exists():
        print(f"error: input not found: {args.in_path}", file=sys.stderr)
        return 1

    pkg = json.loads(args.in_path.read_text(encoding="utf-8"))
    raw_vn = set(pkg.get("vietnamese") or [])
    en_words = {w.strip().lower() for w in (pkg.get("english") or [])}
    en_map_keys = {k.strip().lower() for k in (pkg.get("en_vn_mapping") or {}).keys()}
    curated = load_curated_syllables(args.syllables)

    try:
        baseline = load_baseline(args.baseline_ref, args.repo_root)
    except subprocess.CalledProcessError as e:
        print(f"error: cannot load baseline at {args.baseline_ref}: {e.stderr}",
              file=sys.stderr)
        return 1

    print(f"baseline (curated) @ {args.baseline_ref}: {len(baseline)} entries")
    cleaned, stats = audit(
        raw_vn, baseline, english_words=en_words | en_map_keys, curated_syllables=curated
    )

    blocked, telex_forms = build_blocklist(cleaned)
    moved_en = [
        w for w in MOVED_TO_ENGLISH
        if w not in en_words and w not in en_map_keys
        and not collides_with_vietnamese(w, blocked, telex_forms)
    ]

    print()
    print("=== Audit stats ===")
    for k, v in stats.items():
        print(f"  {k}: {v}")
    if moved_en:
        print(f"  moved_to_english: {moved_en}")

    if args.dry_run:
        return 0

    pkg["vietnamese"] = sorted(cleaned)
    if moved_en:
        pkg["english"] = sorted(en_words | set(moved_en))
    if not args.no_bump:
        pkg["version"] = (pkg.get("version") or 0) + 1

    meta = pkg.get("_meta") or {}
    cleanup_log = meta.get("cleanup") or []
    entry = {
        "at": datetime.now(timezone.utc).isoformat(),
        "rule": ("audit_lexicon.py — drop unused 1-char + drop English/non-VN ASCII leaks "
                 "+ drop phonotactically impossible & OCR typos (Rule 4 & 5)"),
        "before": stats["before"],
        "after": stats["after"],
        "baseline_ref": args.baseline_ref,
        "dropped_phonotactic": stats["dropped_phonotactic"],
        "dropped_english_leak": stats["dropped_english_leak"],
        "dropped_non_vn_ascii": stats["dropped_non_vn_ascii"],
        "dropped_phonotactic_words": [w for w, _ in stats["dropped_phonotactic_all"]],
    }
    if moved_en:
        entry["moved_to_english"] = sorted(moved_en)
    cleanup_log.append(entry)
    meta["cleanup"] = cleanup_log
    pkg["_meta"] = meta

    atomic_write_json(args.out_path, pkg)
    print()
    print(f"new package version: {pkg['version']}")
    print(f"wrote: {args.out_path}")

    if args.sync_resources:
        import os  # noqa: PLC0415
        res_dir = args.repo_root / "vkey/Resources"
        allowed = cleaned | curated

        def _write_lines(path: Path, lines: list[str]) -> None:
            tmp = path.with_name(path.name + ".tmp")
            with open(tmp, "w", encoding="utf-8") as f:
                f.write("".join(f"{l}\n" for l in lines))
                f.flush()
                os.fsync(f.fileno())
            os.replace(tmp, path)

        tsv = res_dir / "autocorrect-syllables.tsv"
        if tsv.exists():
            kept_tsv = [
                l for l in tsv.read_text(encoding="utf-8").splitlines()
                if l.strip() and unicodedata.normalize("NFC", l.split("\t")[0].strip().lower()) in allowed
            ]
            _write_lines(tsv, kept_tsv)
            print(f"synced {tsv}: {len(kept_tsv)} syllables")

        phr = res_dir / "autocorrect-phrases.txt"
        if phr.exists():
            from wiki_common import canonical_syllable_key  # noqa: PLC0415
            best_by_canon: dict[str, tuple[str, int]] = {}
            for l in phr.read_text(encoding="utf-8").splitlines():
                if not l.strip():
                    continue
                phrase_str, _, freq_str = l.partition("\t")
                toks = unicodedata.normalize("NFC", phrase_str.strip().lower()).split()
                if not (2 <= len(toks) <= 4 and all(t in allowed for t in toks)):
                    continue
                clean_p = " ".join(toks)
                freq = int(freq_str.strip()) if freq_str.strip().isdigit() else 100
                ck = " ".join(canonical_syllable_key(t) for t in toks)
                prev = best_by_canon.get(ck)
                if prev is None or freq > prev[1] or (freq == prev[1] and clean_p < prev[0]):
                    best_by_canon[ck] = (clean_p, freq)
            kept_phr = [f"{p}\t{f}" for p, f in sorted(best_by_canon.values(), key=lambda r: r[0])]
            _write_lines(phr, kept_phr)
            print(f"synced {phr}: {len(kept_phr)} phrases (canonical-deduped)")

        en_txt = res_dir / "english-common.txt"
        en_list = sorted({
            w.strip().lower() for w in (pkg.get("english") or [])
            if w.strip().isascii() and w.strip().isalpha()
        })
        _write_lines(en_txt, en_list)
        print(f"synced {en_txt}: {len(en_list)} English words")

    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
