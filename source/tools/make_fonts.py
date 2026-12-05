# 게임에 쓰는 글자만 남긴 한국어 글꼴을 만든다 (웹 용량 절약).
# 스크립트 글자를 고치면 다시 실행: python3 tools/make_fonts.py
import glob, os
from fontTools.ttLib import TTCollection
from fontTools import subset

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
chars = set(chr(c) for c in range(0x20, 0x7F))
chars |= set("·…「」『』《》→←↑↓●○%+-×★☆()[]:;!?,.~'\"")
for f in glob.glob(os.path.join(ROOT, "scripts", "*.gd")):
    chars |= set(open(f, encoding="utf-8").read())
# 번역 파일 글자도 포함
import json as _json
for _f in ["en.json", "names.json"]:
    _p = os.path.join(ROOT, "i18n", _f)
    if os.path.exists(_p):
        chars |= set(open(_p, encoding="utf-8").read())
script_chars = set(chars)
# 이름처럼 나중에 바뀔 수 있는 글자를 위해 자주 쓰는 한글 음절 전부
chars |= set(chr(c) for c in range(0xAC00, 0xD7A4))
chars = {c for c in chars if c.isprintable()}

def make(src, family_hint, out, full_hangul=True):
    col = TTCollection(src)
    font = None
    for f in col.fonts:
        name = f["name"].getDebugName(1) or ""
        if family_hint in name:
            font = f
            break
    assert font is not None, (src, family_hint)
    tmp = "/tmp/_face.otf"
    font.save(tmp)
    opts = subset.Options()
    opts.layout_features = ["*"]
    opts.name_IDs = ["*"]
    f2 = subset.load_font(tmp, opts)
    sub = subset.Subsetter(opts)
    use = chars if full_hangul else {c for c in chars if not (0xAC00 <= ord(c) <= 0xD7A3) or c in script_chars}
    sub.populate(text="".join(use))
    sub.subset(f2)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    subset.save_font(f2, out, opts)
    print(out, os.path.getsize(out) // 1024, "KB")

N = "/usr/share/fonts/opentype/noto/"
make(N + "NotoSansCJK-Regular.ttc", "Noto Sans CJK KR", os.path.join(ROOT, "fonts/body.otf"))
make(N + "NotoSansCJK-Bold.ttc", "Noto Sans CJK KR", os.path.join(ROOT, "fonts/bold.otf"))
make(N + "NotoSerifCJK-Bold.ttc", "Noto Serif CJK KR", os.path.join(ROOT, "fonts/title.otf"), full_hangul=False)

# 중국어(간체) 글꼴: 중국어 번역과 이름, 화면에 쓰는 기호
zh_chars = set(chr(c) for c in range(0x20, 0x7F)) | set("·…「」『』《》→←●○%+-×—（）：，。！？、")
for _f in ["zh.json", "names.json"]:
    _p = os.path.join(ROOT, "i18n", _f)
    if os.path.exists(_p):
        zh_chars |= set(open(_p, encoding="utf-8").read())
for f in glob.glob(os.path.join(ROOT, "scripts", "*.gd")):
    zh_chars |= {c for c in open(f, encoding="utf-8").read() if not (0xAC00 <= ord(c) <= 0xD7A3)}
zh_chars = {c for c in zh_chars if c.isprintable()}
def make_zh(src, out):
    col = TTCollection(src)
    font = [f for f in col.fonts if "SC" in (f["name"].getDebugName(1) or "")][0]
    font.save("/tmp/_zh.otf")
    opts = subset.Options(); opts.layout_features = ["*"]; opts.name_IDs = ["*"]
    f2 = subset.load_font("/tmp/_zh.otf", opts)
    sub = subset.Subsetter(opts); sub.populate(text="".join(zh_chars)); sub.subset(f2)
    subset.save_font(f2, out, opts)
    print(out, os.path.getsize(out) // 1024, "KB")
make_zh(N + "NotoSansCJK-Regular.ttc", os.path.join(ROOT, "fonts/zh_body.otf"))
make_zh(N + "NotoSansCJK-Bold.ttc", os.path.join(ROOT, "fonts/zh_bold.otf"))
make_zh(N + "NotoSerifCJK-Bold.ttc", os.path.join(ROOT, "fonts/zh_title.otf"))
