#!/bin/bash
# Pull and analyze C8 logs.
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-c8
mkdir -p "$OUT"
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/h7-firststage.log'" > "$OUT/device-firststage.log" 2>/dev/null || true
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/h7-kmsg3.txt'" > "$OUT/device-kmsg3.txt" 2>/dev/null || true
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/h7-snap3.txt'" > "$OUT/device-snap3.txt" 2>/dev/null || true
ls -l "$OUT"
echo "=== firststage: NUL ratio + readable lines ==="
python3 - "$OUT/device-firststage.log" <<'PY'
import sys, pathlib
b = pathlib.Path(sys.argv[1]).read_bytes()
nul = b.count(0)
print(f"size={len(b)} nulls={nul} ({100.0*nul/max(1,len(b)):.1f}%)")
t = b.replace(b"\x00", b"\n").decode('utf-8','replace')
lines = [l for l in t.split("\n") if l.strip()]
print("non-empty lines:", len(lines))
for ln in lines[:120]:
    print(ln[:260])
PY
