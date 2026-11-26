#!/bin/bash
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds22
mkdir -p "$OUT"
for f in h7hook.log h7-snap-ds.txt h7-kmsg-ds.txt hilog.txt hilog.bin; do
  "$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/$f 2>/dev/null'" > "$OUT/$f" 2>/dev/null || true
done
ls -l "$OUT" | head
echo "=== fb0 mentions in trace ==="
grep -a 'fb0' "$OUT/h7hook.log" 2>/dev/null | head -20
echo "=== graphics mentions ==="
grep -a 'graphics' "$OUT/h7hook.log" 2>/dev/null | head -10
echo "=== hguard/fb lines count ==="
grep -a -c 'hguard' "$OUT/h7hook.log" 2>/dev/null || true
