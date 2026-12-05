# 스크립트 안의 한글 문자열을 모두 뽑는다 (번역 대상 목록)
import re, json, glob, os, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HANGUL = re.compile(r'[가-힣]')
lit = re.compile(r'"((?:[^"\\\n]|\\.)*)"')
out = {}
for f in sorted(glob.glob(os.path.join(ROOT, "scripts", "*.gd"))):
    name = os.path.basename(f)
    for ln, line in enumerate(open(f, encoding="utf-8"), 1):
        code = line.split("#")[0] if not '"' in line.split("#")[0] or True else line
        for m in lit.finditer(line):
            s = m.group(1)
            if not HANGUL.search(s):
                continue
            # 주석 안 문자열은 제외
            if "#" in line[:m.start()] and line[:m.start()].count('"') % 2 == 0:
                continue
            s = bytes(s, "utf-8").decode("unicode_escape").encode("latin-1").decode("utf-8") if "\\u" in s else s.replace('\\n', '\n').replace('\\"', '"').replace("\\'", "'")
            out.setdefault(s, f"{name}:{ln}")
json.dump(out, open("/tmp/strings_ko.json", "w", encoding="utf-8"), ensure_ascii=False, indent=0)
print(len(out), "strings,", sum(len(k) for k in out), "chars")
