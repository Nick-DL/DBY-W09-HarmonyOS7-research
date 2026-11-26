#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
git -C "$K" show HEAD:drivers/soc/qcom/watchdog_v2.c > /tmp/watchdog_v2.c
wc -l /tmp/watchdog_v2.c
echo "=== misc/ioctl/write ==="
grep -n 'misc_register\|MISC\|power_watchdog\|hw_shutdown\|unlocked_ioctl\|\.write\|\.read\|compat_ioctl' /tmp/watchdog_v2.c | head -40
echo "=== first 120 lines ==="
sed -n '1,120p' /tmp/watchdog_v2.c
