#!/bin/bash
# G4: copy candidate H7 boot-art assets into our scope for offline inspection/conversion,
# check tooling availability (ffmpeg/Pillow), and grab exact PNG dimensions via pure python.
set -eu
SYS=/var/tmp/w10sys
PROD=/var/tmp/w10mnt-sys_prod
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback/assets
mkdir -p "$OUT"
cp "$SYS/system/etc/settings/image/logo/"*.png "$OUT/" 2>/dev/null || true
cp "$PROD/etc/bootanimation/cust_bootvideo.mp4" "$OUT/" 2>/dev/null || true
cp "$SYS/system/etc/param/bootanimation.para" "$OUT/" 2>/dev/null || true
mkdir -p /var/tmp/g4-sut
unzip -o -q "$SYS/system/etc/particle01.zip" -d /var/tmp/g4-sut >/dev/null 2>&1 || true
ls -la "$OUT"
echo "--- tooling ---"
for c in ffmpeg ffprobe python3 pip3 apt-get; do printf '%-10s' "$c"; command -v "$c" || echo absent; done
python3 -c "import PIL; print('Pillow', PIL.__version__)" 2>/dev/null || echo "Pillow: absent"
echo "--- pure-python PNG header parse (no Pillow) ---"
python3 - "$OUT" <<'PY'
import sys, os, struct
d = sys.argv[1]
for n in sorted(os.listdir(d)):
    if not n.lower().endswith('.png'):
        continue
    p = os.path.join(d, n)
    with open(p, 'rb') as fh:
        data = fh.read(64)
    if data[:8] != b'\x89PNG\r\n\x1a\n':
        print(n, 'not png'); continue
    w, h = struct.unpack('>II', data[16:24])
    bitdepth, colortype, comp, filt, interlace = data[24], data[25], data[26], data[27], data[28]
    print('%-18s %dx%d bitdepth=%d colortype=%d' % (n, w, h, bitdepth, colortype))
PY
echo "--- sut inventory (first zip) ---"
ls /var/tmp/g4-sut 2>/dev/null
ls /var/tmp/g4-sut/* 2>/dev/null | head
echo "--- zip listing sizes ---"
unzip -l "$SYS/system/etc/particle01.zip" 2>/dev/null | head -10
echo "--- transitionpic spinner ---"
unzip -l "$SYS/system/etc/transitionpic.zip" 2>/dev/null | head -8
echo DONE
