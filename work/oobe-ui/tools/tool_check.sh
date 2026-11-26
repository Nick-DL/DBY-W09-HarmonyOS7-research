#!/bin/bash
set -u
echo "ffmpeg: $(command -v ffmpeg || echo MISS)"
echo "ffprobe: $(command -v ffprobe || echo MISS)"
echo "rsvg-convert: $(command -v rsvg-convert || echo MISS)"
echo "inkscape: $(command -v inkscape || echo MISS)"
echo "convert(IM): $(command -v convert || echo MISS)"
python3 - <<'PY'
for m in ("PIL","cairosvg"):
    try:
        __import__(m); print(m, "OK")
    except Exception as e:
        print(m, "MISS", type(e).__name__)
PY
ls -la /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback/assets/ 2>/dev/null
