#!/bin/bash
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds22
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7hook.log'" > "$OUT/h7hook.log" 2>/dev/null || true
ls -l "$OUT/h7hook.log"
echo "=== /dev fb0 opens ==="
grep -a -E '/dev/(graphics/)?fb0' "$OUT/h7hook.log" | head -20
echo "=== FBIOGET ioctls ==="
grep -a 'c0084110' "$OUT/h7hook.log" | head -5
grep -a -c 'c0084110' "$OUT/h7hook.log" || true
echo "=== all ioctl req codes top ==="
grep -a -oE 'req [0-9a-f]+' "$OUT/h7hook.log" | sort | uniq -c | sort -rn | head -15
echo "=== IOCTL path lines ==="
grep -a 'IOCTL' "$OUT/h7hook.log" | head -20
