#!/bin/bash
set -u
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-src
echo "=== bootfail_timer.c 100-230 ==="
sed -n '100,230p' "$OUT/bootfail_timer.c"
echo
echo "=== process_action_timer_timeout ==="
grep -n -A40 'process_action_timer_timeout' "$OUT/bootfail_timer.c" | head -80
