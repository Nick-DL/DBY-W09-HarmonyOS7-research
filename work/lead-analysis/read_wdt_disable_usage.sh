#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== wdt_disable usages in huawei_charger.c ==="
grep -n 'wdt_disable\|WATCHDOG_DISABLE\|watchdog' /tmp/huawei_charger.c
echo
echo "=== tree-wide wdt_disable / watchdog_disable ==="
git -C "$K" grep -n 'wdt_disable\|watchdog_disable\|WATCHDOG_DISABLE' HEAD -- 2>/dev/null | head -30
echo
echo "=== context around first wdt_disable use ==="
n=$(grep -n 'wdt_disable' /tmp/huawei_charger.c | head -1 | cut -d: -f1)
[ -n "$n" ] && sed -n "$((n-30)),$((n+40))p" /tmp/huawei_charger.c
