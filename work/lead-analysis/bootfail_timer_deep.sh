#!/bin/bash
set -u
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-src
echo "=== init strings with boot/bbox ==="
strings -a "$A/elf/system/bin/init" | grep -iE 'boot' | grep -E '^/|dev|proc|sys' | head -20
echo
echo "=== kernel bootfail misc device name ==="
grep -n -B3 -A8 'miscdev' "$OUT/hwbootfail_common_full.c" | head -40
echo
echo "=== bootfail_timer.c: action timer expiry handling ==="
git -C "$K" show HEAD:kernel/hwbootfail/common/bootfail_timer.c > "$OUT/bootfail_timer.c" 2>/dev/null
grep -n 'action_name\|reboot\|process_bootfail\|expired\|callback\|ops' "$OUT/bootfail_timer.c" | head -40
echo
echo "=== action timer start/expire section ==="
sed -n '380,520p' "$OUT/bootfail_timer.c"
