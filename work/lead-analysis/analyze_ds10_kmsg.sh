#!/bin/bash
# Analyze ds10 kernel log tail + watchdog events.
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds10
mkdir -p "$OUT"
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/h7-kmsg-ds.txt'" > "$OUT/h7-kmsg-ds.txt" 2>/dev/null || true
ls -l "$OUT/h7-kmsg-ds.txt"
python3 - "$OUT/h7-kmsg-ds.txt" <<'PY'
import sys, pathlib, re
b = pathlib.Path(sys.argv[1]).read_bytes().replace(b'\x00', b'\n').decode('utf-8','replace')
lines = [l for l in b.splitlines() if l.strip()]
print('lines', len(lines))
print('=== wdog/bark/snarl/panic events ===')
for l in lines:
    if re.search(r'wdog|bark|snarl|panic|watchdog|reset|power_off|shutdown', l, re.I):
        print(l[:230])
print('=== last 40 lines ===')
for l in lines[-40:]:
    print(l[:230])
PY
