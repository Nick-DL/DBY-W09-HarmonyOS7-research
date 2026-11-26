#!/bin/bash
# Check ds14 kernel log for H7HOOK lines.
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds14
mkdir -p "$OUT"
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/h7-kmsg-ds.txt'" > "$OUT/h7-kmsg-ds.txt" 2>/dev/null || true
ls -l "$OUT/h7-kmsg-ds.txt"
python3 - "$OUT/h7-kmsg-ds.txt" <<'PY'
import sys, pathlib
b = pathlib.Path(sys.argv[1]).read_bytes().replace(b'\x00', b'\n').decode('latin1')
lines = [l for l in b.splitlines() if l.strip()]
print("lines", len(lines))
for l in lines:
    if 'H7HOOK' in l:
        print(l[:240])
print("--- last 10 lines")
for l in lines[-10:]:
    print(l[:240])
PY
