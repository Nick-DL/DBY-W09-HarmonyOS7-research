#!/bin/bash
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/graphics-line-ds101
echo "=== kmsg panic/oops/backtrace keywords ==="
grep -a -E 'Kernel panic|Oops|BUG:|Unable to handle|Internal error|watchdog|R87-EXEC|Call trace' "$D/h7-kmsg-ds.txt" 2>/dev/null | tail -25
echo
echo "=== last 30 kmsg lines ==="
tail -30 "$D/h7-kmsg-ds.txt" 2>/dev/null | strings
echo
echo "=== rawtrace line count ==="
wc -l "$D/rawtrace.txt"
echo "=== rawtrace last 8 ==="
tail -8 "$D/rawtrace.txt"
