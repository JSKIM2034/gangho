# 스크립트의 한글 문단 중 en.json/zh.json에 없는 것을 찾는다 (새 문구 번역용)
import json, os, re, subprocess
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
subprocess.run(["python3", os.path.join(ROOT, "tools/extract_strings.py")], check=True, capture_output=True)
src = json.load(open("/tmp/strings_ko.json", encoding="utf-8"))
en = json.load(open(os.path.join(ROOT, "i18n/en.json"), encoding="utf-8"))
zh = json.load(open(os.path.join(ROOT, "i18n/zh.json"), encoding="utf-8"))
H = re.compile(r'[가-힣]')
miss = []
for s, where in src.items():
    for para in s.split("\n\n"):
        p = para.strip("\n").strip()
        if p and H.search(p) and (p not in en or p not in zh) and p not in miss:
            miss.append(p)
json.dump(miss, open("/tmp/missing.json", "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print(len(miss), "missing")
for m in miss: print(repr(m))
