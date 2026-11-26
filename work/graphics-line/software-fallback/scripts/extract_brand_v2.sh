#!/bin/bash
set -eu
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback/assets
cd "$A"
# HUAWEI wordmark frame (bright, before particle phase)
ffmpeg -v error -i cust_bootvideo.mp4 -vf "select=eq(n\,240)" -vsync 0 huawei_240.png
python3 - <<'PY'
from PIL import Image
import os
d='/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback/assets'
def crop_pad(im, b, pad):
    return im.crop((max(0,b[0]-pad), max(0,b[1]-pad), min(im.width,b[2]+pad), min(im.height,b[3]+pad)))

hw = Image.open(os.path.join(d,'huawei_240.png')).convert('RGB')
g = hw.convert('L').point(lambda v: 255 if v > 150 else 0)
b = g.getbbox()
print('huawei240 size', hw.size, 'bbox', b)
if b:
    c = crop_pad(hw, b, 18)
    c.save(os.path.join(d,'h7-huawei-wordmark.png'))
    print('saved h7-huawei-wordmark.png', c.size)

fin = Image.open(os.path.join(d,'final_frame.png')).convert('RGB')
# H7 boot final card: wordmark + "Powered by / OpenHarmony".
# detect in the middle band, ignore sparse starfield via two passes
g = fin.convert('L').point(lambda v: 255 if v > 110 else 0)
b = g.getbbox()
print('final bbox', b)
if b:
    c = crop_pad(fin, b, 20)
    c.save(os.path.join(d,'h7-boot-final-card.png'))
    print('saved h7-boot-final-card.png', c.size)
PY
ls -la h7-*.png
