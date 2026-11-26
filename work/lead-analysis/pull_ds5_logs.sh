#!/bin/bash
# Pull ds5 misc stage log and key files.
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds5
mkdir -p "$OUT"
for f in h7-ds.log h7-kmsg-ds.txt hilog.txt; do
  "$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/$f'" > "$OUT/$f" 2>/dev/null || true
done
"$ADB" -s $S shell "su --no-pty -c 'dd if=/dev/block/by-name/misc bs=4096 skip=16 count=8 2>/dev/null'" > "$OUT/misc-region.bin" 2>/dev/null || true
ls -l "$OUT" | head -12
echo "=== ds5 mlog block ==="
python3 "$OUT/../../work/lead-analysis/extract_mlog.py" "$OUT/misc-region.bin" 2>/dev/null || python3 /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/extract_mlog.py "$OUT/misc-region.bin"
echo "=== ds log tail ==="
tail -c 3000 "$OUT/h7-ds.log" | tr -d '\000' | tail -30
