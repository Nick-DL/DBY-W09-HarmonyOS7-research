#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-src
echo "=== 'stage is' occurrences in hwbootfail ==="
git -C "$K" grep -n 'stage is' HEAD -- 'kernel/hwbootfail/*' 'include/chipset_common/hwbootfail/*' 2>/dev/null | head -10
echo
echo "=== boot timer implementation in boot_detector.c ==="
grep -n 'boot_timer\|timer' "$OUT/boot_detector.c" | head -40
echo
echo "=== bootfail_timer.h contents ==="
git -C "$K" show HEAD:include/chipset_common/hwbootfail/chipsets/common/bootfail_timer.h 2>/dev/null | head -120
