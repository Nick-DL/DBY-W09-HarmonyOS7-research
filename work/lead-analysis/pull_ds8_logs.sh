#!/bin/bash
# Pull ds8 artifacts and check PID1 kick / reset timing.
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds8
mkdir -p "$OUT"
for f in h7-ds.log h7-kmsg-ds.txt hilog.txt h7-snap-ds.txt; do
  "$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/$f'" > "$OUT/$f" 2>/dev/null || true
done
ls -l "$OUT" | head -12
echo
echo "=== hungtask / preload / reset in kernel log ==="
python3 - "$OUT/h7-kmsg-ds.txt" <<'PY'
import sys, pathlib, re
b = pathlib.Path(sys.argv[1]).read_bytes().replace(b'\x00', b'\n').decode('utf-8','replace')
lines = [l for l in b.splitlines() if l.strip()]
print('lines', len(lines), 'last:', lines[-1][:120] if lines else '')
pat = re.compile(r'(hungtask|ld\.so|preload|kick|wdog|bark|snarl|panic|reset|init:)', re.I)
for l in lines:
    if pat.search(l):
        print(l[:230])
PY
echo
echo "=== ds log: preload / kick lines ==="
python3 - "$OUT/h7-ds.log" <<'PY'
import sys, pathlib, re
b = pathlib.Path(sys.argv[1]).read_bytes().replace(b'\x00', b'\n').decode('utf-8','replace')
lines = [l for l in b.splitlines() if l.strip()]
for l in lines:
    if re.search(r'(kick|preload|hungtask|exec)', l, re.I):
        print(l[:220])
PY
