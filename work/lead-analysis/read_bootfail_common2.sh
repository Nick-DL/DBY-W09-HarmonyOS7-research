#!/bin/bash
set -u
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-src
echo "=== bootfail_common.c 540-640 ==="
sed -n '540,640p' "$OUT/hwbootfail_common_full.c"
echo
echo "=== bootfail_common.c 860-1000 ==="
sed -n '860,1000p' "$OUT/hwbootfail_common_full.c"
echo
echo "=== qcom is_boot_detector_enabled ==="
grep -n -A12 'is_boot_detector_enabled' "$OUT/kernel_hwbootfail_chipsets_qcom_adapter_qcom.c" | head -40
echo
echo "=== qcom boot_detector_enable parsing ==="
grep -n -B3 -A12 'boot_detector_enable' "$OUT/kernel_hwbootfail_chipsets_qcom_bootfail_qcom.c" "$OUT/hwbootfail_qcom_full.c" 2>/dev/null | head -60
