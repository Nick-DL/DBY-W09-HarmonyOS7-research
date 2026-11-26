#!/bin/bash
set -u
for f in \
  "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds43/43kmsg.txt" \
  "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds44/h7-kmsg-ds.txt" \
  "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds49/h7-kmsg-ds.txt" \
  "/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds50/h7-kmsg-ds.txt" ; do
  if [ -f "$f" ]; then
    echo "== $f"
    echo "  bark:  $(grep -a -c 'wdog-bark' "$f" 2>/dev/null)"
    echo "  snarl: $(grep -a -c 'wdog-snarl' "$f" 2>/dev/null)"
    echo "  bite:  $(grep -a -c -i 'bite' "$f" 2>/dev/null)"
    echo "  last:  $(tail -c 2000 "$f" | tr -c '[:print:]\n' ' ' | tail -3 | head -1 | cut -c1-120)"
  fi
done
