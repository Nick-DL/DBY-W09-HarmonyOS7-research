#!/bin/bash
set -u
W=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
python3 - "$W/ramdisk.img" <<'PY'
import sys, pathlib, zlib
p = pathlib.Path(sys.argv[1])
raw = p.read_bytes()
print("len", len(raw))
print("slice2048", raw[2048:2056].hex())
off = raw.find(bytes([0x1f, 0x8b, 0x08]))
print("off", off, "slice at off", raw[off:off+8].hex())
try:
    d = zlib.decompressobj(16 + zlib.MAX_WBITS)
    out = d.decompress(raw[off:])
    print("zlib ok", len(out), out[:8])
except Exception as e:
    print("zlib fail", e)
PY
