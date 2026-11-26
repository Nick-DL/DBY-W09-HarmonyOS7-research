#!/bin/bash
# Verify the custom kernel Image.gz: gzip integrity + ARM64 Image header magic.
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/kernel-h7-port/Image.gz
S=/var/tmp/parse-stockboot/kernel.bin
for f in "$K" "$S"; do
  echo "== $f =="
  ls -l "$f"
  python3 - "$f" <<'PY'
import sys, gzip, pathlib
b = pathlib.Path(sys.argv[1]).read_bytes()
print("gzip magic:", b[:2].hex(), "size:", len(b))
try:
    d = gzip.decompress(b)
    print("decompressed:", len(d))
    print("head 64:", d[:64].hex())
    magic = d[0x38:0x3c]
    print("arm64 magic@0x38:", magic, "OK" if magic == b"ARM\x64" else "MISSING")
    imgsize = int.from_bytes(d[0x10:0x18], 'little')
    flags = int.from_bytes(d[0x08:0x10], 'little')
    print(f"text_offset={int.from_bytes(d[0x08:0x10],'little'):#x} image_size={imgsize:#x} flags={int.from_bytes(d[0x10:0x18],'little'):#x}")
except Exception as e:
    print("gzip FAIL:", e)
PY
done
