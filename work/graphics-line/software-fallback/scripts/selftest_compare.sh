#!/bin/bash
# Offline self-test of compare_fb_snap.py using a simulated preinit fb-snap.
set -eu
G4=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback
cd "$G4"
mkdir -p prototype/build
python3 - <<'PY'
from PIL import Image
g4='/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback'
im = Image.open(g4+'/assets/splash-h7-rle-preview-1600x2560.png').convert('RGB')
# emulate fb_dump_ppm(step=2): 800x1280 P6
w,h = 800,1280
raw = bytearray(b'P6\n%d %d\n255\n' % (w,h))
for y in range(h):
    for x in range(w):
        r,g,b = im.getpixel((x*2,y*2))
        raw += bytes((r,g,b))
open(g4+'/prototype/build/fb-snap-sim.ppm','wb').write(raw)
PY
echo "== PASS case =="
python3 scripts/compare_fb_snap.py prototype/build/fb-snap-sim.ppm --out-dir prototype/build/snap-ok
echo
echo "== FAIL case (one pixel changed) =="
python3 - <<'PY'
p='/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback/prototype/build/fb-snap-sim.ppm'
d=bytearray(open(p,'rb').read())
# find payload start = after header
i=d.index(b'255\n')+4
d[i+3000]^=0xff
open('/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback/prototype/build/fb-snap-sim-bad.ppm','wb').write(d)
PY
set +e
python3 scripts/compare_fb_snap.py prototype/build/fb-snap-sim-bad.ppm --out-dir prototype/build/snap-bad
rc=$?
set -e
echo "FAIL-case exit code = $rc (expected 1)"
[ "$rc" = "1" ] || { echo "compare_fb_snap self-test FAILED"; exit 1; }
echo "COMPARE SELF-TEST: PASS"
