#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
git -C "$K" show HEAD:drivers/shutdown_wdt/shutdown_wdt_driver.c > /tmp/shutdown_wdt.c 2>/dev/null
git -C "$K" show HEAD:drivers/power/charger/huawei_charger.c > /tmp/huawei_charger.c 2>/dev/null
echo "=== shutdown_wdt_driver.c ($(wc -l < /tmp/shutdown_wdt.c) lines) ==="
sed -n '1,160p' /tmp/shutdown_wdt.c
echo
echo "=== huawei_charger.c: WATCHDOG parts ==="
grep -n -i 'watchdog' /tmp/huawei_charger.c | head -20
echo "=== power_watchdog grep ==="
git -C "$K" grep -n 'power_watchdog' HEAD -- 2>/dev/null | head -20
