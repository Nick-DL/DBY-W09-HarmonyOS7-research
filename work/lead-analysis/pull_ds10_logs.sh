#!/bin/bash
# Pull ds10 hilog and search for HDF/watchdog/reset-related messages.
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds10
mkdir -p "$OUT"
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/hilog.bin'" > "$OUT/hilog.bin" 2>/dev/null || true
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/hilog.txt'" > "$OUT/hilog.txt" 2>/dev/null || true
ls -l "$OUT/hilog.bin" "$OUT/hilog.txt"
python3 - "$OUT/hilog.txt" <<'PY'
import sys, pathlib
b = pathlib.Path(sys.argv[1]).read_bytes().replace(b'\x00', b'\n').decode('latin1')
lines = [l for l in b.splitlines() if l.strip()]
print("lines", len(lines))
import re
for kw in ['watchdog', 'hdf', 'Hdf', 'reset', 'reboot', 'power', 'PMIC', 'pmic', 'wdt', 'Shutdown']:
    hits = [l for l in lines if kw.lower() in l.lower()]
    print(f"--- {kw}: {len(hits)}")
    for l in hits[:8]:
        print("   ", l[:240])
print("=== last 25 lines ===")
for l in lines[-25:]:
    print(l[:240])
PY
