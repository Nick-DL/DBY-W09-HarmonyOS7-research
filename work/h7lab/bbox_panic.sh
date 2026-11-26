#!/bin/bash
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/lab-p1/bbox
for f in "$D"/bbox-2212.txt "$D"/bbox-2200.txt "$D"/bbox-2130.txt; do
  echo "################ $f"
  # find panic-ish markers with context
  grep -n -aE 'Kernel panic|Unable to handle|Internal error|BUG:|kernel BUG|WARNING:|Call trace|PC is at|pc :|epc|watchdog|panic' "$f" | tail -40
  echo "---- last 60 lines"
  tr -d '\000' < "$f" | tail -60
  echo
done
