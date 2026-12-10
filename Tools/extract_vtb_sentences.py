#!/usr/bin/env python3 -I
"""Trích câu từ UD_Vietnamese-VTB (báo chí) làm fixture cho bộ đo tự sửa trên câu thật.

    python3 -I Tools/extract_vtb_sentences.py [thư-mục-VTB] [tệp-ra]

Mặc định: /Volumes/DATA/Claude/_du-lieu/UD_Vietnamese-VTB  →  vkeyTests/Fixtures/real-sentences.txt
Đọc test, dev, train theo thứ tự đó; NFC; bỏ câu < 4 âm tiết tiếng Việt; khử trùng; tối đa 2.000 câu.
Tất định: cùng đầu vào cho cùng byte đầu ra. Không phụ thuộc ngoài thư viện chuẩn.
"""
import os
import sys
import unicodedata

DEFAULT_SRC = "/Volumes/DATA/Claude/_du-lieu/UD_Vietnamese-VTB"
SPLITS = ["test", "dev", "train"]
MAX_SENTENCES = 2000
MIN_SYLLABLES = 4

# Chữ cái tiếng Việt (NFC, chữ thường): a-z trừ f j w z, cộng các chữ có dấu và đ.
_VN_EXTRA = "àáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵđ"
VN_LETTERS = set("abcdeghiklmnopqrstuvxy") | set(_VN_EXTRA)


def is_syllable(token: str) -> bool:
    return bool(token) and all(ch in VN_LETTERS for ch in token.lower())


def sentences(path: str):
    with open(path, encoding="utf-8") as f:
        for line in f:
            if line.startswith("# text ="):
                yield unicodedata.normalize("NFC", line[len("# text ="):].strip())


def main() -> int:
    src = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_SRC
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(root, "vkeyTests/Fixtures/real-sentences.txt")
    seen = set()
    result = []
    for split in SPLITS:
        for s in sentences(os.path.join(src, f"vi_vtb-ud-{split}.conllu")):
            if s in seen:
                continue
            if sum(1 for t in s.split() if is_syllable(t)) < MIN_SYLLABLES:
                continue
            seen.add(s)
            result.append(s)
            if len(result) >= MAX_SENTENCES:
                break
        if len(result) >= MAX_SENTENCES:
            break
    header = (
        "# Câu báo chí từ UD_Vietnamese-VTB (Universal Dependencies), giấy phép CC BY-SA 4.0. "
        "Chỉ dùng cho test, không đóng gói vào app. "
        "Sinh lại: python3 -I Tools/extract_vtb_sentences.py\n"
    )
    with open(out, "w", encoding="utf-8") as f:
        f.write(header)
        for s in result:
            f.write(s + "\n")
    print(f"{len(result)} câu → {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
