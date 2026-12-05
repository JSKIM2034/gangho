# 웹으로 내보내고 엔진 파일(wasm)을 두 조각으로 나눠 docs/에 둔다. GitHub Pages가 docs/를 그대로 보여준다.
# 사용: python3 source/tools/build_web.py
import os, subprocess
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "source")
DOCS = os.path.join(ROOT, "docs")
G = os.environ.get("GODOT", "/home/claude/tools/godot")
os.makedirs(DOCS, exist_ok=True)
subprocess.run([G, "--headless", "--path", SRC, "--export-release", "Web", "../docs/index.html"], check=True, timeout=600)
wasm = os.path.join(DOCS, "index.wasm")
d = open(wasm, "rb").read()
h = (len(d) + 1) // 2
open(os.path.join(DOCS, "w1.wasm"), "wb").write(d[:h])
open(os.path.join(DOCS, "w2.wasm"), "wb").write(d[h:])
os.remove(wasm)
open(os.path.join(DOCS, ".nojekyll"), "w").close()
print("built", sorted(os.listdir(DOCS)))
