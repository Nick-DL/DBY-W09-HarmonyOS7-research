#!/bin/bash
set -u
echo "=== pip install cairosvg (timeout 120s) ==="
timeout 120 pip3 install --quiet cairosvg 2>&1 | tail -8
python3 - <<'PY'
try:
    import cairosvg
    print("cairosvg OK", cairosvg.__version__ if hasattr(cairosvg,'__version__') else '')
except Exception as e:
    print("cairosvg MISS:", type(e).__name__, e)
PY
echo
echo "=== svg samples ==="
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui/extract/HwStartupGuide/full/resources
for f in "$D"/base/media/hos_logotype_dark.svg "$D"/base/media/ic_back.svg "$D"/base/media/icon_select_region.svg; do
  echo "--- $(basename "$f") ($(stat -c%s "$f") B)"
  head -c 400 "$f"; echo
done
