#!/bin/bash
# Pull ds6 artifacts and show data-mount diagnostics + reset timing.
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds6
mkdir -p "$OUT"
for f in h7-ds.log h7-kmsg-ds.txt hilog.txt h7-snap-ds.txt; do
  "$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/$f'" > "$OUT/$f" 2>/dev/null || true
done
"$ADB" -s $S shell "su --no-pty -c 'dd if=/dev/block/by-name/misc bs=4096 skip=16 count=8 2>/dev/null'" > "$OUT/misc-region.bin" 2>/dev/null || true
ls -l "$OUT" | head -12
echo
echo "=== mlog stage block ==="
python3 /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/extract_mlog.py "$OUT/misc-region.bin" 2>/dev/null | head -60
echo
echo "=== ds.log data diagnostics ==="
python3 - "$OUT/h7-ds.log" <<'PY'
import sys, pathlib, re
b = pathlib.Path(sys.argv[1]).read_bytes().replace(b'\x00', b'\n').decode('utf-8','replace')
lines = [l for l in b.splitlines() if l.strip()]
keep = [l for l in lines if re.search(r'(data |blk node|sb hex|kfd|mfd|mount |usr |hilog|stub|kick|chroot|exec|watchdog)', l, re.I)]
for l in keep[:80]:
    print(l[:220])
PY
echo
echo "=== kernel log tail ==="
python3 - "$OUT/h7-kmsg-ds.txt" <<'PY'
import sys, pathlib
b = pathlib.Path(sys.argv[1]).read_bytes().replace(b'\x00', b'\n').decode('utf-8','replace')
lines = [l for l in b.splitlines() if l.strip()]
print('lines', len(lines))
for l in lines[-15:]:
    print(l[:220])
PY
