#!/bin/bash
B=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/harness-v2/build/ds107
echo "=== ds107 init oprobe strings ==="
strings "$B/init" | grep -a -E 'oprobe|preopen|oobe touch' | head
echo "=== compiled preinit oprobe count ==="
grep -c oprobe "$B/h7_preinit_ds107.c" 2>/dev/null || echo "no compiled file match"
echo "=== ds106 vs ds107 init size ==="
ls -l /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/harness-v2/build/ds106/init "$B/init" | awk '{print $5, $9}'
