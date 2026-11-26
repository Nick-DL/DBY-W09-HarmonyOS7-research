#!/bin/bash
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds20
mkdir -p "$OUT"
for f in h7-snap-ds.txt h7-kmsg-ds.txt h7hook.log hilog.txt hilog.bin; do
  "$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/$f 2>/dev/null || cat /cache/$f'" > "$OUT/$f" 2>/dev/null || true
done
ls -l "$OUT" | head -10
echo "=== CHILDREN section count ==="
grep -a -c '=== CHILDREN ===' "$OUT/h7-snap-ds.txt" 2>/dev/null || true
