#!/bin/bash
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/graphics-line-ds109
echo "=== preinit-status panic lines ==="
grep -a -E 'panic_on_oops|printk 8' "$D/preinit-status.txt" | tail -6
echo
echo "=== kmsg around R87-EXEC (20 before / 80 after) ==="
python3 - "$D/h7-kmsg-ds.txt" <<'PY'
import sys, re
lines = open(sys.argv[1], 'r', errors='replace').read().splitlines()
idx = [i for i,l in enumerate(lines) if 'R87-EXEC-RENDER' in l]
print("marker count:", len(idx))
if idx:
    i = idx[-1]
    lo = max(0, i-10); hi = min(len(lines), i+90)
    for l in lines[lo:hi]:
        print(l[:220])
PY
