#!/bin/bash
# Pull C6 evidence files from device into outputs/candidate-h7-c6/.
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-c6
mkdir -p "$OUT"
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/h7-firststage.log'" > "$OUT/device-firststage.log" 2>/dev/null || true
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/h7-kmsg3.txt'" > "$OUT/device-kmsg3.txt" 2>/dev/null || true
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/h7-snap3.txt'" > "$OUT/device-snap3.txt" 2>/dev/null || true
"$ADB" -s $S shell "su --no-pty -c 'dd if=/dev/block/by-name/misc bs=4096 skip=16 count=8 2>/dev/null'" > "$OUT/misc-region.bin" 2>/dev/null || true
echo "=== firststage readable ==="
strings -a "$OUT/device-firststage.log" | head -40
echo "=== file sizes ==="
ls -l "$OUT"
