#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-src
git -C "$K" show HEAD:kernel/hwbootfail/common/bootfail_common.c > "$OUT/hwbootfail_common_full.c" 2>/dev/null
git -C "$K" show HEAD:kernel/hwbootfail/chipsets/qcom/bootfail_qcom.c > "$OUT/hwbootfail_qcom_full.c" 2>/dev/null
git -C "$K" show HEAD:kernel/hwbootfail/common/bootfail_common.h > "$OUT/hwbootfail_common.h" 2>/dev/null
echo "=== bootfail ioctl command macros ==="
grep -n '_IOW\|_IOR\|_IO(' "$OUT/hwbootfail_common_full.c" | head -40
echo
echo "=== include/hwbootfail headers ==="
git -C "$K" ls-tree -r --name-only HEAD 2>/dev/null | grep -iE 'hwbootfail.*\.h$|bootfail.*\.h$' | head -10
echo
echo "=== qcom pwk timer code ==="
sed -n '230,300p' "$OUT/hwbootfail_qcom_full.c"
