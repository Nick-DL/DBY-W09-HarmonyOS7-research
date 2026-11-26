#!/bin/bash
set -u
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
D=$P/outputs/graphics-line-ds100
mkdir -p "$D"
cd "$D"
python3 - <<'PY'
from PIL import Image
import pathlib
d = pathlib.Path('/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/graphics-line-ds100')
names = []
for i in range(6):
    src = d / f"oobe-snap-{i}.ppm"
    if src.exists():
        im = Image.open(src)
        out = d / f"oobe-snap-{i}.png"
        im.save(out)
        names.append(out)
        print("saved", out, im.size)
# contact sheet 3x2
if len(names) == 6:
    ims = [Image.open(n) for n in names]
    w, h = ims[0].size
    scale = 0.25
    tw, th = int(w*scale), int(h*scale)
    cols, rows = 3, 2
    sheet = Image.new("RGB", (cols*tw, rows*th), (0,0,0))
    for idx, im in enumerate(ims):
        im2 = im.resize((tw, th))
        sheet.paste(im2, ((idx % cols)*tw, (idx // cols)*th))
    sheet.save(d / "oobe-contact-sheet-device.png")
    print("contact sheet saved", sheet.size)
PY
