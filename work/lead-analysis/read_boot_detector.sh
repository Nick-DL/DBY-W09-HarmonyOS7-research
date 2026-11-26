#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-src
git -C "$K" show HEAD:kernel/hwbootfail/core/boot_detector.c > "$OUT/boot_detector.c" 2>/dev/null
echo "=== boot_detector.c reboot decision area (lines 150-260) ==="
sed -n '150,260p' "$OUT/boot_detector.c"
echo
echo "=== enable / boot_detector_enable checks ==="
grep -n 'boot_detector_enable\|detector_enable\|g_boot_detector\|enabled' "$OUT/boot_detector.c" | head -30
