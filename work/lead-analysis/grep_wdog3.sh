#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
SRC=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-src
echo "=== wdog functions in smb5-lib.c ==="
grep -n 'wdog' "$SRC/smb5-lib.c" | head -40
echo
echo "=== files with wdog in huawei charger driver ==="
git -C "$K" grep -l 'wdog' HEAD -- drivers/huawei_platform/power/ 2>/dev/null | head -10
echo
echo "=== who calls smblib_wdog/WDOG in kernel (all) ==="
git -C "$K" grep -n 'BARK_BITE_WDOG_PET\|wdog_bark_irq_handler\|wdog_snarl_irq_handler' HEAD -- '*.c' 2>/dev/null | head -20
echo
echo "=== dt wd_bark_time defaults ==="
git -C "$K" grep -n 'wd-bark-time\|wd_bark_time\|wd-snarl-time' HEAD -- '*.dtsi' 2>/dev/null | head -10
