#!/bin/bash
# Pull raw hilog.bin (base64) from the device cache and hexdump its head.
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds19
mkdir -p "$OUT"
"$ADB" -s $S shell "su --no-pty -c 'ls -l /cache/h7-bringup/hilog.bin 2>&1; base64 /cache/h7-bringup/hilog.bin 2>/dev/null'" > "$OUT/hilog.bin.b64" 2>/dev/null || true
grep -v '^-rw\|ls:' "$OUT/hilog.bin.b64" | base64 -d > "$OUT/hilog.bin" 2>/dev/null || true
ls -l "$OUT/hilog.bin" "$OUT/hilog.bin.b64" 2>/dev/null
echo "=== head hexdump ==="
xxd -l 256 "$OUT/hilog.bin" 2>/dev/null | head -20
echo "=== strings sample ==="
strings -a "$OUT/hilog.bin" 2>/dev/null | head -30
