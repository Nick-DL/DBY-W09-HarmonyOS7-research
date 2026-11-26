#!/bin/bash
# Pull ds18 evidence and summarize timeline.
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds18
mkdir -p "$OUT"
for f in h7hook.log hilog.txt h7-kmsg-ds.txt h7-snap-ds.txt; do
  "$ADB" -s $S shell "su --no-pty -c 'cat /cache/$f 2>/dev/null || cat /cache/h7-bringup/$f'" > "$OUT/$f" 2>/dev/null || true
done
ls -l "$OUT" | head -8
echo "=== h7hook TICK count and last TICK ts ==="
grep -a 'TICK' "$OUT/h7hook.log" 2>/dev/null | tail -3
grep -a -c 'TICK' "$OUT/h7hook.log" 2>/dev/null
echo "=== last 40 non-TICK lines ==="
grep -a -v 'TICK' "$OUT/h7hook.log" 2>/dev/null | tail -40
echo
echo "=== kmsg tail 20 ==="
python3 - "$OUT/h7-kmsg-ds.txt" <<'PY'
import sys, pathlib
b = pathlib.Path(sys.argv[1]).read_bytes().replace(b'\x00', b'\n').decode('latin1','replace')
lines=[l for l in b.splitlines() if l.strip()]
print('lines', len(lines))
for l in lines[-20:]:
    print(l[:230])
PY
echo
echo "=== hilog: unique service names ==="
python3 - "$OUT/hilog.txt" <<'PY'
import sys, pathlib, re, collections
b = pathlib.Path(sys.argv[1]).read_bytes().replace(b'\x00', b'\n').decode('latin1','replace')
lines=[l for l in b.splitlines() if l.strip()]
print('lines', len(lines))
c=collections.Counter(re.findall(r'\[([A-Za-z][A-Za-z0-9_]{2,})\]', b))
for n,k in c.most_common(25):
    print(f'  {n}: {k}')
PY
