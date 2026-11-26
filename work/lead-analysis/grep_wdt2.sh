#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
SRC=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-src
F="$SRC/drivers_soc_qcom_watchdog_v2.c"
echo "=== watchdog_v2 user_pet / sysfs / attrs ==="
grep -n 'user_pet\|sysfs\|attribute\|DEVICE_ATTR\|pet_time\|bark_time\|bite_time\|qwdt\|user_pet_enable' "$F" | head -50
echo
echo "=== git grep sources ==="
for pat in 'reboot_wdt' 'reboot_watchdog' 'wdog_snarl' 'pm8150b_charger' 'qwdt_pet'; do
  echo "--- $pat"
  git -C "$K" grep -l "$pat" HEAD 2>/dev/null | head -6
done
