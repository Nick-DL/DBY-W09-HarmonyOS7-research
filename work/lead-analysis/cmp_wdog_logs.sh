#!/bin/bash
for f in /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/graphics-line-ds98/kmsg-tail.txt /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/graphics-line-ds91/k91.txt; do
  echo "== $f =="
  [ -f "$f" ] || { echo missing; continue; }
  grep -a -E 'wdog|R87-EXEC|Kernel panic|Call trace|Unable to handle' "$f" | tail -12
  echo "-- total lines: $(wc -l < "$f")"
done
