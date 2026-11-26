#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
git -C "$K" show HEAD:drivers/power/charger/huawei_charger.c > /tmp/huawei_charger.c
echo "lines: $(wc -l < /tmp/huawei_charger.c)"
echo "=== grep watchdog occurrences ==="
grep -n -i 'watchdog' /tmp/huawei_charger.c
echo
echo "=== attr table region ==="
sed -n '640,690p' /tmp/huawei_charger.c
echo
echo "=== sysfs store/show region ==="
sed -n '730,900p' /tmp/huawei_charger.c
