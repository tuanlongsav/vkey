#!/usr/bin/env python3
"""
Tools/clean_english_lexicon.py — lọc và chuẩn hoá từ điển tiếng Anh của vkey
(`lexicon-update.json["english"]` và bản nhúng offline `vkey/Resources/english-common.txt`)
bằng giao với từ điển chính tả/ngữ nghĩa chuẩn:

  - SCOWL (`en-wl/wordlist`, size ≤ 60 + `data/hacker`), giấy phép permissive (MIT/BSD-like)
  - Open English WordNet (`globalwordnet/english-wordnet`), giấy phép CC BY 4.0
  - `wordfreq` ('en', top 12.000), mã Apache-2.0 / dữ liệu CC BY-SA 4.0

Mục tiêu:
  1. Loại ~150 token 2 ký tự rác / chuỗi phím Telex (`aa`, `aw`, `af`, `ar`, `ff`, `ss`,
     `ch`, `ng`, `ph`, `th`, `bb`, `cc`…) — chỉ giữ tập từ 2 chữ cái tiếng Anh thực sự
     (`VALID_2CHAR_ENGLISH`).
  2. Loại rác web/mạng xã hội từ `wordfreq` thô (`tinh`, `didnt`, `dont`, `alot`, `cuz`,
     `der`, `des`, `und`, `von`, `lmao`, `omg`…) và mã viết tắt không nguyên âm ngoài danh
     sách công nghệ chọn lọc.
  3. Bổ sung các từ tiếng Anh phổ thông (chữ thường, có trong SCOWL hoặc OEWN, nằm trong
     top 12.000 `wordfreq`, không trùng `en_vn_mapping`) và danh sách công nghệ/hệ sinh thái
     macOS (`CURATED_TECH_ENGLISH`).

Dùng:
    ~/.cache/vkey-lexicon-build/.venv/bin/python -B Tools/clean_english_lexicon.py \\
        --scowl ~/.cache/vkey-lexicon-build/scowl \\
        --scowl-db ~/.cache/vkey-lexicon-build/scowl.db \\
        --oewn ~/.cache/vkey-lexicon-build/oewn \\
        --sync-bundle [--no-bump] [--dry-run]

License: GPL-3.0 (như phần còn lại của dự án).
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

from lexicon_common import add_source, atomic_write_json

REPO = Path(__file__).resolve().parent.parent

# Từ tiếng Anh 2 chữ cái thật + một số ký hiệu/đơn vị/công nghệ thông dụng, KHÔNG chứa
# chuỗi phím Telex 2 ký tự (`aa`, `aw`, `af`, `ar`, `ax`, `aj`, `ee`, `oo`, `ow`, `uw`,
# `dd`, `ff`, `ss`) và KHÔNG chứa phụ âm đầu tiếng Việt (`ch`, `ng`, `nh`, `ph`, `th`, `tr`).
VALID_2CHAR_ENGLISH: set[str] = {
    # Từ tiếng Anh độc lập phổ biến
    "ad", "ah", "am", "an", "as", "at", "be", "by", "do", "ex", "go", "he",
    "hi", "id", "if", "in", "is", "it", "me", "my", "no", "of", "oh", "ok",
    "on", "or", "ox", "so", "to", "uh", "um", "up", "us", "we",
    # Công nghệ / đơn vị / danh xưng / địa danh rất phổ biến
    "ai", "cd", "cm", "db", "dj", "dr", "eu", "fm", "gb", "hd", "hr", "io",
    "ip", "jr", "kb", "kg", "km", "lb", "mb", "mg", "ml", "mm", "mr", "ms",
    "os", "oz", "pc", "pi", "pm", "pr", "qa", "tb", "tv", "ui", "uk", "ux",
    "vr", "vs",
}

# Thuật ngữ công nghệ, lập trình, thương hiệu/hệ sinh thái phổ biến trên macOS mà SCOWL/OEWN
# có thể chưa có đủ hoặc ghi dạng viết hoa. Bỏ `gif` (= "gì" tiếng Việt quá phổ biến); giữ
# `usa` vì `SpellDecisionEngine` dùng nó để khôi phục viết hoa "USA" (còn gõ thường `usa`
# vẫn ra "úa" theo mặc định `.vietnameseFirst`/`.balanced`).
CURATED_TECH_ENGLISH: set[str] = {
    "airpods", "amazon", "android", "anthropic", "api", "apis", "app", "apps",
    "ascii", "async", "autocorrect", "autofill", "autoplay", "autosave", "await",
    "aws", "azure", "backend", "bbc", "benchmark", "benchmarks", "blog", "blogs",
    "bluetooth", "canva", "cassette", "celsius", "ceo", "chatgpt", "cholesterol",
    "chrome", "claude", "cli", "cloudflare", "cnn", "com", "commit", "commits",
    "config", "configs", "confluence", "covid", "cpu", "css", "csv", "cyber",
    "debian", "dev", "devops", "devs", "diy", "dmg", "dna", "dns", "docker",
    "docx", "dvd", "ebay", "edu", "email", "emails", "emoji", "enum", "facebook",
    "fahrenheit", "fbi", "fda", "fifa", "figma", "firefox", "formatter", "frontend",
    "fullstack", "gameplay", "gcp", "gdp", "gemini", "gigabit", "gigabyte", "git",
    "github", "gitlab", "gmail", "golang", "google", "gov", "gps", "gpu", "gui",
    "gzip", "hdd", "hdmi", "hiv", "html", "http", "https", "ibm", "icloud", "ide",
    "inc", "instagram", "ios", "ipad", "ipados", "iphone", "iso", "itunes",
    "javascript", "jira", "jpeg", "jpg", "json", "jwt", "kilobyte", "kubernetes",
    "linkedin", "linter", "linux", "llm", "llms", "login", "logout", "ltd",
    "macbook", "macos", "markdown", "megabyte", "mov", "mrs", "mysql", "nasa",
    "nato", "nba", "net", "netflix", "netlify", "nextjs", "nfl", "nginx",
    "nintendo", "nodejs", "nosql", "notion", "npu", "nyc", "oauth", "ocr", "offline",
    "online", "openai", "org", "outlook", "param", "params", "pdf", "phd",
    "photocopy", "photon", "playstation", "png", "podcast", "postgres",
    "postgresql", "pptx", "python", "quark", "quart", "quota", "ram", "react",
    "rebase", "redis", "refactor", "regex", "repo", "repos", "rust", "safari",
    "screenshot", "screenshots", "sdk", "seo", "signin", "signup", "slack",
    "spotify", "spreadsheet", "spreadsheets", "sql", "sqlite", "ssd", "ssh",
    "ssl", "stash", "struct", "svg", "swift", "tar", "teams", "telegram",
    "telemetry", "terabyte", "tiktok", "tls", "toml", "trackpad", "trackpoint",
    "transistor", "trello", "trumpet", "tsv", "tuple", "twitter", "typescript",
    "uber", "ubuntu", "unicode", "usa", "usb", "usd", "utf", "vercel", "vlog", "vpn",
    "webhook", "webp", "whatsapp", "wifi", "windows", "workflow", "workflows",
    "xbox", "xcode", "xlsx", "xml", "yaml", "youtube", "zip", "zoom",
}


def load_scowl(scowl_dir: Path, scowl_db: Path, size: int = 60) -> tuple[set[str], set[str], set[str]]:
    """Trả về `(scowl_lower, scowl_proper, scowl_hacker)` từ SCOWL SQLite + `data/hacker`."""
    scowl_bin = scowl_dir / "scowl"
    if not scowl_db.exists():
        with (scowl_dir / "data/scowl-pre.txt").open("rb") as f:
            subprocess.run([str(scowl_bin), "--db", str(scowl_db), "import"],
                           stdin=f, check=True, cwd=scowl_dir)
    res = subprocess.run(
        [str(scowl_bin), "--db", str(scowl_db), "word-list", str(size),
         "A,B,C,D,Z", "--variant-level=2"],
        capture_output=True, text=True, check=True, cwd=scowl_dir,
    )
    lower: set[str] = set()
    proper: set[str] = set()
    for line in res.stdout.splitlines():
        w = line.strip()
        if not w or not w.isascii() or not w.isalpha():
            continue
        if w.islower():
            lower.add(w)
        elif len(w) >= 3 and w[0].isupper() and w[1:].islower():
            proper.add(w.lower())

    hacker: set[str] = set()
    hacker_path = scowl_dir / "data/hacker"
    if hacker_path.exists():
        for line in hacker_path.read_text(encoding="utf-8").splitlines():
            if ":" not in line or line.startswith("#"):
                continue
            for tok in re.findall(r"[A-Za-z]+", line.split(":", 1)[1]):
                if len(tok) >= 3:
                    hacker.add(tok.lower())
    return lower, proper, hacker


def load_oewn(oewn_dir: Path) -> set[str]:
    """Trích toàn bộ lemma đơn chữ thường từ Open English WordNet (`src/yaml/entries-*.yaml`)."""
    words: set[str] = set()
    key_re = re.compile(r"^([a-z][a-z]+):$")
    for path in sorted((oewn_dir / "src/yaml").glob("entries-*.yaml")):
        for line in path.read_text(encoding="utf-8").splitlines():
            m = key_re.match(line)
            if m:
                words.add(m.group(1))
    return words


def clean_english(
    current: set[str],
    en_vn_keys: set[str],
    scowl_lower: set[str],
    scowl_proper: set[str],
    scowl_hacker: set[str],
    oewn_words: set[str],
    top_n: int = 12000,
) -> tuple[list[str], dict]:
    import wordfreq  # noqa: PLC0415

    # Từ đã có trong gói: giữ nếu hợp lệ theo SCOWL (gồm cả danh từ riêng chuẩn như America/London),
    # OEWN, hacker hoặc danh sách công nghệ.
    valid_existing = scowl_lower | scowl_proper | oewn_words | scowl_hacker | CURATED_TECH_ENGLISH
    # Từ bổ sung mới từ wordfreq: chỉ nhận từ chữ thường chuẩn (không kéo thêm tên riêng lẻ).
    valid_new = scowl_lower | oewn_words | scowl_hacker

    wf_top = {
        w for w in wordfreq.top_n_list("en", top_n)
        if w.isascii() and w.isalpha() and w.islower()
    }

    kept: set[str] = set()
    for w in current | wf_top | CURATED_TECH_ENGLISH:
        w = w.strip().lower()
        if not w.isascii() or not w.isalpha():
            continue
        if len(w) == 2:
            if w in VALID_2CHAR_ENGLISH:
                kept.add(w)
            continue
        if len(w) < 3:
            continue
        if not any(c in "aeiouy" for c in w) and w not in CURATED_TECH_ENGLISH:
            continue
        if w in current or w in CURATED_TECH_ENGLISH:
            if w in valid_existing:
                kept.add(w)
        else:
            if w in valid_new and w not in en_vn_keys:
                kept.add(w)

    dropped = sorted(current - kept)
    added = sorted(kept - current)
    return sorted(kept), {
        "before": len(current),
        "after": len(kept),
        "dropped_total": len(dropped),
        "dropped_2char": sum(1 for w in dropped if len(w) == 2),
        "dropped_3plus": sum(1 for w in dropped if len(w) >= 3),
        "added_total": len(added),
        "dropped_3plus_all": [w for w in dropped if len(w) >= 3],
        "added_sample": added[:30],
    }


def atomic_write_lines(path: Path, lines: list[str]) -> None:
    tmp = path.with_name(path.name + ".tmp")
    try:
        with open(tmp, "w", encoding="utf-8") as f:
            f.write("".join(f"{w}\n" for w in lines))
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, path)
    except BaseException:
        tmp.unlink(missing_ok=True)
        raise


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--in", dest="in_path", type=Path, default=REPO / "lexicon-update.json")
    ap.add_argument("--out", dest="out_path", type=Path, default=None)
    ap.add_argument("--scowl", type=Path, required=True, help="thư mục clone en-wl/wordlist")
    ap.add_argument("--scowl-db", type=Path, required=True, help="đường tệp scowl.db SQLite")
    ap.add_argument("--oewn", type=Path, required=True, help="thư mục clone globalwordnet/english-wordnet")
    ap.add_argument("--top-n", type=int, default=12000, help="top-N wordfreq EN để bổ sung từ chuẩn")
    ap.add_argument("--sync-bundle", action="store_true",
                    help="đồng bộ vkey/Resources/english-common.txt từ english[] đã lọc")
    ap.add_argument("--bundle-out", type=Path, default=REPO / "vkey/Resources/english-common.txt")
    ap.add_argument("--no-bump", action="store_true", help="giữ nguyên pkg['version']")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args(argv)
    out_path = args.out_path or args.in_path

    pkg = json.loads(args.in_path.read_text(encoding="utf-8"))
    cur_en = {w.strip().lower() for w in (pkg.get("english") or []) if w.strip()}
    en_vn_keys = {k.strip().lower() for k in (pkg.get("en_vn_mapping") or {}).keys()}

    scowl_lower, scowl_proper, scowl_hacker = load_scowl(args.scowl, args.scowl_db)
    oewn_words = load_oewn(args.oewn)
    cleaned, stats = clean_english(
        cur_en, en_vn_keys, scowl_lower, scowl_proper, scowl_hacker, oewn_words, top_n=args.top_n
    )

    print(f"SCOWL(60) lower={len(scowl_lower):,}, proper={len(scowl_proper):,}, hacker={len(scowl_hacker):,}; OEWN={len(oewn_words):,}")
    for k, v in stats.items():
        print(f"  {k}: {v}")

    if args.dry_run:
        return 0

    pkg["english"] = cleaned
    # Giữ bất biến `english[] ∩ en_vn_mapping == ∅`: bất kỳ từ nào vừa vào `english[]`
    # (vd từ CURATED_TECH_ENGLISH) được gỡ khỏi `en_vn_mapping` để không phình gói.
    en_cleaned_set = set(cleaned)
    mapping = pkg.get("en_vn_mapping")
    if isinstance(mapping, dict):
        pruned_map = [k for k in list(mapping.keys()) if k.strip().lower() in en_cleaned_set]
        for k in pruned_map:
            del mapping[k]
        if pruned_map:
            print(f"pruned {len(pruned_map)} overlapping keys from en_vn_mapping: {sorted(pruned_map)}")
    if not args.no_bump:
        pkg["version"] = int(pkg.get("version") or 0) + 1

    meta = pkg.setdefault("_meta", {})
    meta["license_of_aggregate"] = "CC BY-SA 4.0"
    add_source(meta, {
        "name": "common-vietnamese-syllables (@hieuthi)",
        "url": "https://github.com/vietnameselanguage/syllable",
        "license": "Open-source / curated baseline",
        "used_for": "vietnamese[] baseline (7,184 syllables)",
    })
    add_source(meta, {
        "name": "wordfreq (Robyn Speer)",
        "url": "https://github.com/rspeer/wordfreq",
        "license": "Apache-2.0 (code) / CC BY-SA 4.0 (data)",
        "used_for": "english[] & autocorrect-syllables.tsv Zipf frequencies",
    })
    add_source(meta, {
        "name": "SCOWL (Spell Checker Oriented Word Lists)",
        "url": "https://github.com/en-wl/wordlist",
        "license": "Permissive (MIT/BSD-compatible)",
        "used_for": "english[] validation & Resources/english-common.txt",
    })
    add_source(meta, {
        "name": "Open English WordNet (OEWN)",
        "url": "https://github.com/globalwordnet/english-wordnet",
        "license": "CC BY 4.0",
        "used_for": "english[] semantic lemma validation",
    })
    meta.setdefault("cleanup", []).append({
        "at": datetime.now(timezone.utc).isoformat(),
        "rule": "clean_english_lexicon.py — intersect wordfreq with SCOWL(60) ∪ OEWN ∪ curated tech; drop 2-char Telex/web noise",
        "before": stats["before"],
        "after": stats["after"],
        "dropped_2char": stats["dropped_2char"],
        "dropped_3plus": stats["dropped_3plus"],
        "added_total": stats["added_total"],
    })

    atomic_write_json(out_path, pkg)
    print(f"wrote {out_path} (version={pkg['version']}, english={len(cleaned):,})")

    if args.sync_bundle:
        atomic_write_lines(args.bundle_out, cleaned)
        print(f"wrote {args.bundle_out}: {len(cleaned):,} words, {args.bundle_out.stat().st_size:,} bytes")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
