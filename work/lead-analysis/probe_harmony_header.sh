#!/bin/bash
set -u
W=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
echo "== bytes 2032..2128 =="
xxd -s 2032 -l 96 "$W/ramdisk.img"
echo "== find all gzip magics =="
python3 - "$W/ramdisk.img" <<'PY'
import sys, pathlib
b = pathlib.Path(sys.argv[1]).read_bytes()
i = 0
hits = []
while True:
    j = b.find(b"\x1f\x8b\x08", i)
    if j < 0: break
    hits.append(j); i = j + 1
    if len(hits) > 20: break
print("gzip hits:", hits)
i = 0
hits2 = []
while True:
    j = b.find(b"HV", i)
    if j < 0: break
    hits2.append(j); i = j + 1
    if len(hits2) > 20: break
print("HV hits (first 20):", hits2)
print("first 32 bytes:", b[:32].hex())
PY
