#!/usr/bin/env python3
"""
Tools/wiki_common.py — tiện ích dùng chung cho `count_phrase_freq.py` và
`mine_collocations.py`: lọc bài bot Wikipedia tiếng Việt, chuẩn hoá văn bản,
tách token, và danh sách hư từ biên rút từ `UD_Vietnamese-VTB`.

License: GPL-3.0 (như phần còn lại của dự án).
"""

from __future__ import annotations

import re
import unicodedata

# Bài sinh học / thiên văn tạo tự động hàng loạt trên Wikipedia tiếng Việt (chiếm >700k bài
# ngắn trong bộ 20231101.vi: "X là một loài bọ cánh cứng trong họ Y. Loài này được ...").
# Nếu giữ nguyên sẽ đẩy các mảnh mẫu (`hoa trong`, `cánh cứng trong`, `bướm đêm trong`,
# `nhện trong`, `rêu trong`, `miêu tả khoa học`) lên top tần suất.
_BOT_STUB_RE = re.compile(
    r"là một (?:loài|chi|phân loài|họ) .{1,90}? trong họ "
    r"|là một (?:tiểu hành tinh|ngôi sao|thiên hà|cụm sao|hố va chạm)\b",
    re.IGNORECASE,
)

# Tiêu đề mục chuẩn cuối bài Wikipedia (không phải câu tiếng Việt tự nhiên).
_WIKI_BOILERPLATE_LINES = frozenset({
    "chú thích", "tham khảo", "liên kết ngoài", "xem thêm",
    "đọc thêm", "thể loại", "bản mẫu", "nguồn tham khảo", "ghi chú",
})

# Chữ cái (kể cả dấu rời U+0300–036F nếu NFC còn sót) | xuống dòng | ký tự khác không phải khoảng trắng.
TOKEN_RE = re.compile(r"(?:[^\W\d_]|[\u0300-\u036f])+|\n|[^\s]")
LETTERS_RE = re.compile(r"(?:[^\W\d_]|[\u0300-\u036f])+\Z")

# Danh sách hư từ biên rút từ UD_Vietnamese-VTB (ADP, CCONJ, SCONJ, DET, AUX, PART):
# CHỈ dùng để chặn cụm COLLOCATION MỚI sinh từ thống kê (không bao giờ xoá mục từ ghép /
# thành ngữ chuẩn đã có trong từ điển như `tồn tại`, `hiện tại`, `đối với`, `trong khi`,
# `tuy nhiên`, `mặc dù`).
NO_START_FUNCTION_WORDS: frozenset[str] = frozenset({
    "bằng", "bởi", "các", "cho", "của", "cũng", "do", "đã", "đang", "đây",
    "để", "đến", "đó", "ấy", "hay", "hoặc", "khi", "lại", "mà", "một", "này",
    "nên", "nếu", "như", "nhưng", "những", "ở", "quá", "rằng", "rất", "rồi",
    "sẽ", "tại", "theo", "thì", "từ", "và", "vào", "vẫn", "vậy", "về", "vì",
    "với",
})

NO_END_FUNCTION_WORDS: frozenset[str] = frozenset({
    "bằng", "bị", "bởi", "các", "chỉ", "cho", "có", "của", "cũng", "do",
    "dưới", "đã", "đang", "để", "đến", "được", "hay", "hoặc", "khi", "là",
    "mà", "mấy", "mỗi", "mọi", "một", "nên", "nếu", "như", "nhưng", "những",
    "ở", "rằng", "rất", "sẽ", "tại", "theo", "thì", "trên", "trong", "từ",
    "từng", "và", "vài", "vào", "vẫn", "về", "vì", "với",
})

_TONE_COMBINING = {0x0301: "1", 0x0300: "2", 0x0309: "3", 0x0303: "4", 0x0323: "5"}


def nfc_lower(text: str) -> str:
    return unicodedata.normalize("NFC", text.strip().lower())


def canonical_syllable_key(word: str) -> str:
    """Khoá bất biến vị trí dấu thanh (`hòa` == `hoà`, `tụy` == `tuỵ`, khớp `VietnameseSyllableKey`)."""
    nfd = unicodedata.normalize("NFD", nfc_lower(word))
    tone = "0"
    base_chars: list[str] = []
    for ch in nfd:
        cp = ord(ch)
        if cp in _TONE_COMBINING:
            tone = _TONE_COMBINING[cp]
        else:
            base_chars.append(ch)
    return unicodedata.normalize("NFC", "".join(base_chars)) + tone


def is_wiki_bot_stub(text: str) -> bool:
    """True nếu bài Wikipedia là bài stub tạo tự động ngắn (sinh học / thiên văn)."""
    if not text:
        return True
    if len(text) < 850 and _BOT_STUB_RE.search(text[:280]):
        return True
    return False


def clean_wiki_text(text: str, filter_bots: bool = True) -> str | None:
    """Làm sạch bài Wikipedia trước khi đếm n-gram. Trả `None` nếu là bài bot stub."""
    if not text:
        return None
    if filter_bots and is_wiki_bot_stub(text):
        return None
    lines = []
    for line in text.splitlines():
        stripped = line.strip()
        if not stripped:
            lines.append("")
            continue
        if stripped.lower() in _WIKI_BOILERPLATE_LINES:
            lines.append("")
            continue
        lines.append(stripped)
    return "\n".join(lines)


def token_runs(text: str):
    """Sinh các đoạn token chữ cái liên tiếp (NFC + chữ thường); mọi dấu câu/xuống dòng ngắt."""
    norm = unicodedata.normalize("NFC", text).lower()
    run: list[str] = []
    for m in TOKEN_RE.finditer(norm):
        tok = m.group()
        if LETTERS_RE.match(tok):
            run.append(tok)
        else:
            if run:
                yield run
                run = []
    if run:
        yield run
