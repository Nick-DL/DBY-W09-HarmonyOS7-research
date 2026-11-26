#!/bin/bash
# Parse WKI-W10 donor boot/ramdisk images and check component image filesystems.
set -u
W=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/parse_huawei_boot.py
O=/var/tmp/w10parse
rm -rf "$O"; mkdir -p "$O"
echo "=== donor ramdisk.img ==="
python3 "$P" "$W/ramdisk.img" "$O/ramdisk" 2>&1 | head -40
echo "=== donor boot.img ==="
python3 "$P" "$W/boot.img" "$O/boot" 2>&1 | head -30
echo "=== component image magic at 1024 (erois=E2E1F5E0 LE) ==="
for f in chip_prod sys_prod vendor cust system; do
  printf '%s: ' "$f"
  xxd -s 1024 -l 4 -p "$W/$f.img" 2>/dev/null
done
echo "=== head of ramdisk payload (file type) ==="
for f in "$O/ramdisk/ramdisk.bin" "$O/boot/ramdisk.bin"; do
  if [ -s "$f" ]; then printf '%s: ' "$f"; xxd -l 8 -p "$f"; fi
done
echo "=== try decompress donor ramdisk.bin to cpio listing ==="
python3 - "$O/ramdisk/ramdisk.bin" <<'PY'
import sys, gzip, pathlib
p = pathlib.Path(sys.argv[1])
b = p.read_bytes()
try:
    d = gzip.decompress(b)
    print("gz ok", len(b), "->", len(d))
except Exception as e:
    print("not gzip:", e); d = b
pos = 0
n = 0
while pos + 110 <= len(d):
    if d[pos:pos+6] not in (b'070701', b'070702'):
        print("stop at", pos); break
    f = [int(d[pos+6+i*8:pos+14+i*8], 16) for i in range(13)]
    nm = d[pos+110:pos+110+f[11]-1].decode('utf-8', 'replace')
    doff = (pos+110+f[11]+3)//4*4
    pos = (doff+f[6]+3)//4*4
    if nm == 'TRAILER!!!':
        print("TRAILER, entries:", n); break
    print(f"  {oct(f[1])} {f[6]:>9} {nm}")
    n += 1
PY
