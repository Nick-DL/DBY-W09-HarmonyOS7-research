#!/bin/bash
# Pull ds2 evidence (fresh after run) and show misc stage log tail + ds log head/tail.
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds2
mkdir -p "$OUT"
for f in h7-ds.log hilog.bin hilog.txt h7-kmsg-ds.txt h7-snap-ds.txt; do
  "$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/$f'" > "$OUT/$f" 2>/dev/null || true
done
"$ADB" -s $S shell "su --no-pty -c 'dd if=/dev/block/by-name/misc bs=4096 skip=16 count=8 2>/dev/null'" > "$OUT/misc-region.bin" 2>/dev/null || true
ls -l "$OUT"
echo
echo "=== misc stage log (python: bytes after last marker) ==="
python3 - "$OUT/misc-region.bin" <<'PY'
import sys, pathlib, re
b = pathlib.Path(sys.argv[1]).read_bytes()
i = b.rfind(b"h7-direct-secondstage start")
print("marker at", i)
seg = b[i:i+3000] if i >= 0 else b[:2000]
for r in re.finditer(rb"[\x20-\x7e\n\r\t]{2,}", seg):
    print(r.group().decode('utf-8','replace'))
PY
echo
echo "=== ds log head ==="
head -c 3000 "$OUT/h7-ds.log" | strings | head -60
echo
echo "=== ds log tail ==="
tail -c 6000 "$OUT/h7-ds.log" | strings | tail -50
