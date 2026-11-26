#!/bin/bash
set -u
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
D=$P/outputs/graphics-line-ds94
echo "=== compare_fb_snap ==="
python3 "$P/work/graphics-line/software-fallback/scripts/compare_fb_snap.py" "$D/fb-snap-splash.ppm" 2>&1 | tail -10
echo "=== convert to png ==="
python3 - "$D" <<'PY'
import sys
from PIL import Image
import pathlib
d = pathlib.Path(sys.argv[1])
im = Image.open(d / "fb-snap-splash.ppm")
im.save(d / "fb-snap-splash.png")
print("png saved", im.size)
PY
