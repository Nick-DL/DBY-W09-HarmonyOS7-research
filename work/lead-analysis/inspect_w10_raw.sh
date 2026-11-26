#!/bin/bash
# Inspect WKI-W10 donor image headers and ramdisk contents.
set -u
W=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
for f in boot.img ramdisk.img package_info.img; do
  echo "== $f =="
  xxd -l 64 "$W/$f"
  echo
done
echo "== strings in first 4KB of ramdisk.img =="
head -c 4096 "$W/ramdisk.img" | strings | head -20
echo "== scan ramdisk.img for gzip / cpio / fdt magic offsets =="
python3 - "$W/ramdisk.img" <<'PY'
import sys, pathlib
b = pathlib.Path(sys.argv[1]).read_bytes()
for name, magic in (("gzip", b"\x1f\x8b\x08"), ("cpio", b"070701"), ("fdt", b"\xd0\x0d\xfe\xed"), ("ANDROID!", b"ANDROID!")):
    offs = []
    i = 0
    while True:
        j = b.find(magic, i)
        if j < 0: break
        offs.append(j); i = j + 1
        if len(offs) >= 10: break
    print(name, offs)
PY
echo "== try decompress each gzip offset and list cpio =="
python3 - "$W/ramdisk.img" <<'PY'
import sys, pathlib, gzip
b = pathlib.Path(sys.argv[1]).read_bytes()
i = 0
while True:
    j = b.find(b"\x1f\x8b\x08", i)
    if j < 0: break
    i = j + 1
    try:
        d = gzip.decompress(b[j:])
    except Exception as e:
        try:
            import zlib
            d = zlib.decompressobj(16+zlib.MAX_WBITS).decompress(b[j:])
        except Exception as e2:
            print(f"offset {j}: gzip decode failed {e2}"); continue
    print(f"offset {j}: decompressed {len(d)} bytes, head={d[:8]!r}")
    pos = 0; n = 0
    while pos + 110 <= len(d):
        if d[pos:pos+6] not in (b"070701", b"070702"):
            print("  cpio stop at", pos); break
        f = [int(d[pos+6+k*8:pos+14+k*8], 16) for k in range(13)]
        nm = d[pos+110:pos+110+f[11]-1].decode('utf-8','replace')
        doff = (pos+110+f[11]+3)//4*4
        pos = (doff+f[6]+3)//4*4
        if nm == "TRAILER!!!":
            print("  entries:", n); break
        print(f"  {oct(f[1])} {f[6]:>9} {nm}")
        n += 1
    break
PY
