#!/bin/bash
# Verify the generated splash asset end-to-end on the host:
#   1. compile prototype/host_splash_test.c (same C decoder & data as preinit)
#   2. decode -> PPM
#   3. compare pixel-exact with the Python RLE preview
#   4. report hashes / sizes / fingerprint
set -eu
G4=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback
OUT="$G4/prototype/build"
mkdir -p "$OUT"
cd "$G4"
echo "== [1/4] compile host decoder test =="
gcc -O2 -Wall -Wextra -Wno-unused-parameter -o "$OUT/host_splash_test" prototype/host_splash_test.c
ls -la "$OUT/host_splash_test"
echo
echo "== [2/4] decode RLE -> PPM =="
"$OUT/host_splash_test" "$OUT/splash-host.ppm"
echo
echo "== [3/4] compare with Python RLE preview (pixel exact) =="
python3 - <<'PY'
from PIL import Image
import sys
g4 = '/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback'
im = Image.open(g4 + '/assets/splash-h7-rle-preview-1600x2560.png').convert('RGB')
ref = im.tobytes()
raw = open(g4 + '/prototype/build/splash-host.ppm', 'rb').read()
# parse P6 header
assert raw[:2] == b'P6', 'not P6'
parts = raw.split(b'\n', 3)
assert len(parts) == 4
w, h = [int(x) for x in parts[1].split()]
maxv = int(parts[2])
pix = parts[3]
assert (w, h) == im.size, 'size mismatch %r vs %r' % ((w, h), im.size)
assert maxv == 255
assert len(pix) == w * h * 3, 'payload size %d vs %d' % (len(pix), w * h * 3)
n_diff = sum(1 for a, b in zip(pix, ref) if a != b)
print('size=%dx%d payload=%d bytes, differing bytes=%d' % (w, h, len(pix), n_diff))
if n_diff != 0:
    sys.exit('PIXEL MISMATCH')
print('RESULT: EXACT MATCH (C decoder == Python RLE preview)')
PY
echo
echo "== [4/4] hashes / fingerprints =="
sha256sum data/splash_section.h assets/splash-h7-1600x2560.png \
          assets/splash-h7-rle-preview-1600x2560.png prototype/build/host_splash_test \
    | tee "$G4/data/splash-hashes.txt"
echo
cat data/splash-decode-check.txt
echo
echo "== header size estimate =="
python3 - <<'PY'
import re
g4='/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback'
t=open(g4+'/data/splash_section.h').read()
runs=int(re.search(r'splash_run_count\[(\d+)\]', t).group(1))
print('header text bytes =', len(t.encode()))
print('runs =', runs, '=> rodata bytes ~', 2*runs + runs + 4*(2560+1) + 64*4)
PY
echo
echo "SPLASH VERIFY: PASS"
