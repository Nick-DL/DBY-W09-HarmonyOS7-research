#!/bin/bash
# Pull the LD_PRELOAD trace log from cache and show the tail (last actions before reset).
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds15
mkdir -p "$OUT"
"$ADB" -s $S shell "su --no-pty -c 'ls -l /cache/h7hook.log 2>&1; cat /cache/h7hook.log 2>/dev/null'" > "$OUT/h7hook.log" 2>/dev/null || true
ls -l "$OUT/h7hook.log"
echo "=== total lines ==="
wc -l "$OUT/h7hook.log" 2>/dev/null || true
echo "=== head 20 ==="
head -20 "$OUT/h7hook.log" 2>/dev/null
echo "=== tail 120 ==="
tail -120 "$OUT/h7hook.log" 2>/dev/null
