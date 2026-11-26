#!/bin/bash
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds21
mkdir -p "$OUT"
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/h7-snap-ds.txt'" > "$OUT/h7-snap-ds.txt" 2>/dev/null || true
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/h7-kmsg-ds.txt'" > "$OUT/h7-kmsg-ds.txt" 2>/dev/null || true
ls -l "$OUT/h7-snap-ds.txt"
echo "=== PROCS sections: ==="
grep -a -c '=== PROCS ===' "$OUT/h7-snap-ds.txt" || true
