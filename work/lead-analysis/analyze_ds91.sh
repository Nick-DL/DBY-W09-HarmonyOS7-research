#!/bin/bash
set -u
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/graphics-line-ds91
echo "=== preinit-status mask/devrefresh/vdi lines ==="
grep -a -E 'mask_maleoon|vdi_|devrefresh|binderfs_mount|binder_open' "$D/st91.txt" | tail -30
echo
echo "=== hilog parse: mesa/egl/hvgr/fb0/lodvendor ==="
python3 - "$D/h91.bin" <<'PY'
import sys
sys.path.insert(0, "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis")
from parse_hilog import parse, LEVELS, TYPES
msgs = parse(sys.argv[1])
print("hilog msgs:", len(msgs))
pats = ("mesa", "MESA", "egl", "EGL", "hvgr", "maleoon", "fb0", "LoadVendorDriver", "render", "graphic", "drm")
for m in msgs:
    c = m["content"]
    if any(p in c for p in pats):
        print(f"[{LEVELS.get(m['level'])}] {m['tag']}: {c[:200]}")
PY
echo
echo "=== kmsg last 40 lines (strings) ==="
tail -c 6000 "$D/k91.txt" | strings | tail -40
