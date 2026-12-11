# 번역 소스(t1~t3)를 합쳐 i18n/en.json, i18n/zh.json, i18n/names.json을 만든다
import json, os, re, sys, importlib.util
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
units = json.load(open(os.path.join(ROOT, "i18n/units_ko.json"), encoding="utf-8"))
T = {}; EXTRA = {}; NAMES = {}
for n in ["t1", "t2", "t3", "t4", "t5", "t6", "t7", "t8"]:
    spec = importlib.util.spec_from_file_location(n, os.path.join(ROOT, f"tools/i18n_src/{n}.py"))
    m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
    T.update(m.T)
    EXTRA.update(getattr(m, "EXTRA", {})); NAMES.update(getattr(m, "NAMES", {}))
PH = re.compile(r'%[+]?(?:\.\d)?[sdf]')
en, zh = {}, {}
skip = set()
missing = []
for i, u in enumerate(units):
    ko = u["ko"]
    if i not in T:
        missing.append((i, ko)); continue
    e, z = T[i]
    # 자리표시자 수가 맞는지 검사 (%% 제외)
    k_ph = PH.findall(ko.replace("%%", ""))
    for lang, t in (("en", e), ("zh", z)):
        t_ph = PH.findall(t.replace("%%", ""))
        if len(k_ph) != len(t_ph):
            print("자리표시자 불일치", i, lang, repr(ko), repr(t)); sys.exit(1)
    en[ko] = e; zh[ko] = z
for k, (e, z) in EXTRA.items():
    k_ph = PH.findall(k.replace("%%", ""))
    for lang, t in (("en", e), ("zh", z)):
        if len(k_ph) != len(PH.findall(t.replace("%%", ""))):
            print("자리표시자 불일치(EXTRA)", lang, repr(k), repr(t)); sys.exit(1)
    en[k] = e; zh[k] = z
json.dump(en, open(os.path.join(ROOT, "i18n/en.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=0)
json.dump(zh, open(os.path.join(ROOT, "i18n/zh.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=0)
json.dump(NAMES, open(os.path.join(ROOT, "i18n/names.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=0)
print("번역", len(en), "/ 빠짐", len(missing))
for i, ko in missing:
    print("  빠짐", i, repr(ko))
