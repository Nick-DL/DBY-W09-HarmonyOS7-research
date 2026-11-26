#!/bin/bash
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/graphics-line-ds128
echo "=== parse hilog.bin for render/RS/EGL/display tags ==="
python3 - "$D/hilog.bin" <<'PY'
import sys
sys.path.insert(0, "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis")
try:
    from parse_hilog import parse, LEVELS
except Exception as e:
    print("parse import failed:", e)
    sys.exit(0)
msgs = parse(sys.argv[1])
print("total hilog msgs:", len(msgs))
pats = ("render", "Render", "RS", "EGL", "egl", "display", "Display", "composer", "Composer",
        "allocator", "Allocator", "hilog", "graphic", "Scene", "vulkan", "Vulkan")
count = 0
for m in msgs:
    tag = m.get("tag", "")
    c = m.get("content", "")
    if any(p in tag or p in c for p in pats):
        count += 1
        if count <= 80:
            print(f"[{LEVELS.get(m['level'],'?')}] {tag}: {c[:180]}")
print("matched:", count)
PY
