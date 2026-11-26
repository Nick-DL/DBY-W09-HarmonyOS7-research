#!/bin/bash
# Pull ds4 artifacts and analyze reset timing / watchdog events.
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds4
mkdir -p "$OUT"
for f in h7-ds.log hilog.bin hilog.txt h7-kmsg-ds.txt h7-snap-ds.txt; do
  "$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/$f'" > "$OUT/$f" 2>/dev/null || true
done
"$ADB" -s $S shell "su --no-pty -c 'dd if=/dev/block/by-name/misc bs=4096 skip=16 count=8 2>/dev/null'" > "$OUT/misc-region.bin" 2>/dev/null || true
ls -l "$OUT" | head -14
echo "=== watchdog/power events in kernel log ==="
python3 - "$OUT/h7-kmsg-ds.txt" <<'PY'
import sys, pathlib, re
b = pathlib.Path(sys.argv[1]).read_bytes().replace(b'\x00', b'\n').decode('utf-8','replace')
lines = [l for l in b.splitlines() if l.strip()]
print('lines', len(lines))
last = lines[-1] if lines else ''
print('last line:', last[:200])
pat = re.compile(r'(wdog|watchdog|bark|snarl|hw_shutdown|power_watchdog|H7MLOG|panic|reset)', re.I)
for l in lines:
    if pat.search(l):
        print(l[:220])
PY
