#!/bin/bash
# Pull ds3 artifacts and summarize the H7MLOG stage log + hilog text.
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds3
mkdir -p "$OUT"
for f in h7-ds.log hilog.bin hilog.txt h7-kmsg-ds.txt h7-snap-ds.txt; do
  "$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/$f'" > "$OUT/$f" 2>/dev/null || true
done
ls -l "$OUT" | head -12
echo
echo "=== H7MLOG stage lines from kernel log ==="
python3 - "$OUT/h7-kmsg-ds.txt" <<'PY'
import sys, pathlib
b = pathlib.Path(sys.argv[1]).read_bytes().replace(b'\x00', b'\n').decode('utf-8','replace')
lines = [l for l in b.splitlines() if 'H7MLOG' in l]
for l in lines:
    i = l.find('[H7MLOG] ')
    print(l[i+9:i+250] if i >= 0 else l[:200])
PY
echo
echo "=== hilog.txt tail ==="
tail -c 5000 "$OUT/hilog.txt" | tr -d '\000' | tail -60
