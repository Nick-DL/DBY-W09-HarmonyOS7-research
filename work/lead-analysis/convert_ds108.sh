#!/bin/bash
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/graphics-line-ds108
python3 - "$D" <<'PY'
import sys
from PIL import Image
import pathlib
d = pathlib.Path(sys.argv[1])
for i in range(4):
    src = d / f"oobe-snap-{i}.ppm"
    if src.exists():
        im = Image.open(src)
        out = d / f"oobe-snap-{i}.png"
        im.save(out)
        print("saved", out.name, im.size)
PY
