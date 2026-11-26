#!/bin/bash
# Pull ds1 evidence and extract the captured HiLog messages.
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds1
mkdir -p "$OUT"
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/hilog.bin'" > "$OUT/hilog.bin" 2>/dev/null || true
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/h7-ds.log'" > "$OUT/h7-ds.log" 2>/dev/null || true
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/h7-kmsg-ds.txt'" > "$OUT/h7-kmsg-ds.txt" 2>/dev/null || true
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/h7-snap-ds.txt'" > "$OUT/h7-snap-ds.txt" 2>/dev/null || true
"$ADB" -s $S shell "su --no-pty -c 'dd if=/dev/block/by-name/misc bs=4096 skip=256 count=128 2>/dev/null'" > "$OUT/misc-ring.bin" 2>/dev/null || true
ls -l "$OUT"
echo
echo "=== hilog.bin printable extraction ==="
python3 - "$OUT/hilog.bin" <<'PY'
import sys, pathlib, re
b = pathlib.Path(sys.argv[1]).read_bytes()
print("size", len(b))
runs = [m.group().decode('utf-8','replace') for m in re.finditer(rb"[\x20-\x7e\n\t]{5,}", b)]
print("runs", len(runs))
for r in runs[:200]:
    print(r.replace("\n"," | ")[:300])
PY
