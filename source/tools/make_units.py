# 번역 단위 만들기: 문자열을 문단(\n\n) 단위로 나눠 번호를 붙인다
import json, os, re, subprocess
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
subprocess.run(["python3", os.path.join(ROOT, "tools/extract_strings.py")], check=True)
src = json.load(open("/tmp/strings_ko.json", encoding="utf-8"))
HANGUL = re.compile(r'[가-힣]')
units = []
seen = set()
for s, where in src.items():
    for para in s.split("\n\n"):
        p = para.strip("\n").strip()
        if not p or not HANGUL.search(p) or p in seen:
            continue
        seen.add(p)
        units.append({"ko": p, "where": where})
json.dump(units, open(os.path.join(ROOT, "i18n/units_ko.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print(len(units), "units", sum(len(u["ko"]) for u in units), "chars")
