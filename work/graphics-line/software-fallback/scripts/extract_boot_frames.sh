#!/bin/bash
# G4: extract representative frames from the H7 custom boot video + spinner frames.
set -eu
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback/assets
SYS=/var/tmp/w10sys
cd "$OUT"
rm -rf video-frames transition-frames
mkdir -p video-frames transition-frames
echo "=== ffprobe ==="
ffprobe -v error -select_streams v:0 -show_entries stream=width,height,r_frame_rate,nb_frames,duration,codec_name -of default=noprint_wrappers=1 cust_bootvideo.mp4
echo "=== extract frames 0/24/48/96 ==="
ffmpeg -v error -i cust_bootvideo.mp4 -vf "select=eq(n\,0)+eq(n\,24)+eq(n\,48)+eq(n\,96)" -vsync 0 video-frames/frame_%02d.png
ls -la video-frames
echo "=== extract bootstrap spinner PNGs ==="
unzip -o -q "$SYS/system/etc/transitionpic.zip" -d /var/tmp/g4-trans 2>/dev/null || true
cp "/var/tmp/g4-trans/transition_pic/loading 24dp_0000.png" transition-frames/spinner_0000.png 2>/dev/null || true
cp "/var/tmp/g4-trans/transition_pic/loading 24dp_0020.png" transition-frames/spinner_0020.png 2>/dev/null || true
ls -la transition-frames
echo "=== Pillow check ==="
python3 - <<'PY'
try:
    from PIL import Image
    print('Pillow', Image.__version__ if hasattr(Image, '__version__') else 'ok')
    import os
    d = '/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback/assets'
    for sub in ('video-frames', 'transition-frames'):
        p = os.path.join(d, sub)
        if not os.path.isdir(p):
            continue
        for n in sorted(os.listdir(p)):
            im = Image.open(os.path.join(p, n))
            print(sub, n, im.size, im.mode)
except Exception as e:
    print('Pillow missing:', e)
PY
echo DONE
