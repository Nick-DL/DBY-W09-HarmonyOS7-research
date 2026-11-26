#!/bin/bash
set -eu
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback/assets
cd "$A"
# final frame of the H7 custom boot animation (HarmonyOS wordmark + Powered by OpenHarmony)
ffmpeg -v error -i cust_bootvideo.mp4 -vf "select=eq(n\,479)" -vsync 0 final_frame.png
# bright HUAWEI wordmark frame
cp video-frames/late_01.png huawei_frame.png
python3 - <<'PY'
from PIL import Image
import os
d='/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback/assets'
def bbox_region(im, box, thr):
    r = im.crop(box).convert('L')
    m = r.point(lambda v: 255 if v > thr else 0)
    b = m.getbbox()
    if not b:
        return None
    return (box[0]+b[0], box[1]+b[1], box[0]+b[2], box[1]+b[3])

fin = Image.open(os.path.join(d,'final_frame.png')).convert('RGB')
print('final size', fin.size)
# whole-frame bright bbox
g = fin.convert('L').point(lambda v: 255 if v > 120 else 0)
print('final bright bbox', g.getbbox())
# split: main wordmark top area, powered-by bottom-right area
b1 = bbox_region(fin, (0, 0, fin.width, fin.height*2//3), 120)
b2 = bbox_region(fin, (fin.width*2//3, fin.height*2//3, fin.width, fin.height), 100)
print('wordmark bbox', b1, 'powered bbox', b2)
def crop_pad(im, b, pad=24):
    if not b: return None
    return im.crop((max(0,b[0]-pad), max(0,b[1]-pad), min(im.width,b[2]+pad), min(im.height,b[3]+pad)))
if b1:
    crop_pad(fin,b1).save(os.path.join(d,'h7-harmonyos-wordmark.png'))
if b2:
    crop_pad(fin,b2,12).save(os.path.join(d,'h7-powered-by.png'))

hw = Image.open(os.path.join(d,'huawei_frame.png')).convert('RGB')
g2 = hw.convert('L').point(lambda v: 255 if v > 150 else 0)
b3 = g2.getbbox()
print('huawei bbox', b3)
if b3:
    crop_pad(hw,b3,16).save(os.path.join(d,'h7-huawei-wordmark.png'))
PY
ls -la *.png final_frame.png 2>/dev/null | head -20
