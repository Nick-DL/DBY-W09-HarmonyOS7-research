#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-src
mkdir -p "$OUT"
for f in drivers/soc/qcom/watchdog_v2.c drivers/shutdown_wdt/shutdown_wdt_driver.c drivers/hungtask/hungtask_user.c drivers/huawei_platform/power/hw_kstate/hw_kpwd.c include/soc/qcom/watchdog.h; do
  name=$(echo "$f" | tr '/' '_')
  git -C "$K" show "HEAD:$f" > "$OUT/$name" 2>/dev/null && echo "saved $name ($(wc -l < "$OUT/$name") lines)"
done
ls -l "$OUT"
