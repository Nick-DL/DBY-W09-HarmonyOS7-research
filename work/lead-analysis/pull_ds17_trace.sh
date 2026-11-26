#!/bin/bash
# Pull ds17 timestamped trace; show the tail before the reset.
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds17
mkdir -p "$OUT"
"$ADB" -s $S shell "su --no-pty -c 'ls -l /cache/h7hook.log; cat /cache/h7hook.log'" > "$OUT/h7hook.log" 2>/dev/null || true
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/h7-kmsg-ds.txt'" > "$OUT/h7-kmsg-ds.txt" 2>/dev/null || true
ls -l "$OUT/h7hook.log" "$OUT/h7-kmsg-ds.txt" 2>/dev/null
echo "=== lines ==="
wc -l "$OUT/h7hook.log" 2>/dev/null
echo "=== head 30 ==="
head -30 "$OUT/h7hook.log" 2>/dev/null
echo "=== tail 150 ==="
tail -150 "$OUT/h7hook.log" 2>/dev/null
