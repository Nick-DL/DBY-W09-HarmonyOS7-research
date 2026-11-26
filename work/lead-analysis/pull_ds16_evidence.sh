#!/bin/bash
# Pull ds16 evidence: h7hook.log content, kmsg tail, snapshot summary.
set -u
ADB="/mnt/d/Program Files/platform-tools/adb.exe"
S=YOUR_DEVICE_SERIAL
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds16
mkdir -p "$OUT"
"$ADB" -s $S shell "su --no-pty -c 'ls -l /cache/h7hook.log; cat /cache/h7hook.log'" > "$OUT/h7hook.log" 2>/dev/null || true
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/h7-kmsg-ds.txt'" > "$OUT/h7-kmsg-ds.txt" 2>/dev/null || true
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/h7-snap-ds.txt'" > "$OUT/h7-snap-ds.txt" 2>/dev/null || true
"$ADB" -s $S shell "su --no-pty -c 'cat /cache/h7-bringup/hilog.txt'" > "$OUT/hilog.txt" 2>/dev/null || true
echo "=== h7hook.log size ==="
wc -l "$OUT/h7hook.log" 2>/dev/null; ls -l "$OUT/h7hook.log"
echo "=== h7hook.log head 40 ==="
head -40 "$OUT/h7hook.log" 2>/dev/null
echo "=== h7hook.log tail 80 ==="
tail -80 "$OUT/h7hook.log" 2>/dev/null | tr -d '\000'
echo
echo "=== TICK count ==="
grep -c '^TICK' "$OUT/h7hook.log" 2>/dev/null || true
echo "=== unique open/ioctl lines (top 40) ==="
grep -E '^(OPEN|OPENAT|IOCTL)' "$OUT/h7hook.log" 2>/dev/null | sort | uniq -c | sort -rn | head -40
