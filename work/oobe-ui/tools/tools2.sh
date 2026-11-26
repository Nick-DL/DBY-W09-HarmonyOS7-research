#!/bin/bash
set -u
echo "pip3: $(command -v pip3 || echo MISS)"
echo "python3: $(command -v python3)"
python3 -m pip --version 2>&1 | head -2
echo "ffmpeg svg decoders:"
ffmpeg -hide_banner -decoders 2>/dev/null | grep -i -E 'svg|librsvg' | head -5 || echo none
echo "ffmpeg demuxers svg:"
ffmpeg -hide_banner -demuxers 2>/dev/null | grep -i svg | head -5 || echo none
echo "python modules:"
python3 - <<'PY'
for m in ("svglib","reportlab","cairosvg","wand","skia"):
    try:
        __import__(m); print(m,"OK")
    except Exception:
        print(m,"MISS")
PY
