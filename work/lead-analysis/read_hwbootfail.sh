#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-src
for f in kernel/hwbootfail/common/bootfail_common.c kernel/hwbootfail/chipsets/qcom/adapter_qcom.c kernel/hwbootfail/chipsets/qcom/bootfail_qcom.c kernel/hwbootfail/common/adapter_common.c; do
  n=$(echo "$f" | tr '/' '_')
  git -C "$K" show "HEAD:$f" > "$OUT/$n" 2>/dev/null && echo "saved $n ($(wc -l < "$OUT/$n") lines)"
done
echo
echo "=== reset/reboot/pet logic in hwbootfail ==="
grep -rn 'msm_stop_pet\|reboot\|reset\|WDOG\|wdog\|restart\|shutdown_wdt\|poweroff' "$OUT"/kernel_hwbootfail* 2>/dev/null | head -40
echo
echo "=== invalid stage / stage handling ==="
grep -rn 'invalid stage\|stage' "$OUT"/kernel_hwbootfail* 2>/dev/null | head -30
