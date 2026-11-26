#!/bin/bash
set -eu
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback/assets
cd "$A"
ffmpeg -v error -i cust_bootvideo.mp4 -vf "select=eq(n\,420)+eq(n\,470)" -vsync 0 video-frames/late_%02d.png
ls -la video-frames
python3 - <<'PY'
import os
from PIL import Image
d='/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback/assets/video-frames'
for n in sorted(os.listdir(d)):
    if not n.startswith('late_'):
        continue
    im = Image.open(os.path.join(d,n)).convert('L')
    bbox = im.point(lambda v: 255 if v > 160 else 0).getbbox()
    print(n, im.size, 'bright_bbox', bbox)
PY
