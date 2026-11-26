#!/bin/bash
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds23
mkdir -p "$OUT"
"$ADB" -s $S pull /cache/h7-bringup/fb-snap.ppm "$OUT/fb-snap.ppm" 2>&1 | tail -1
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/h7-kmsg-ds.txt'" > "$OUT/h7-kmsg-ds.txt" 2>/dev/null || true
ls -l "$OUT/fb-snap.ppm" "$OUT/h7-kmsg-ds.txt" 2>/dev/null
head -c 32 "$OUT/fb-snap.ppm" | xxd | head -2
