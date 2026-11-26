#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-src
echo "=== find 'invalid stage' ==="
git -C "$K" grep -n 'invalid stage' HEAD 2>/dev/null | head -10
echo
echo "=== bootfail_qcom.c 1-160 ==="
sed -n '1,160p' "$OUT/hwbootfail_qcom_full.c"
echo
echo "=== ioctl_boot_timer implementation (common) ==="
sed -n '660,770p' "$OUT/hwbootfail_common_full.c"
