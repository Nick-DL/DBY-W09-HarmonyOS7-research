#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== grep short_timer_timeout in kernel source ==="
git -C "$K" grep -n 'short_timer_timeout' HEAD 2>/dev/null | head -20
echo
echo "=== defaults / adapter init timers ==="
git -C "$K" grep -n -B3 -A12 'short_timer_timeout_value =' HEAD 2>/dev/null | head -80
echo
echo "=== BOOT_SHORT_TIMER / timer defines in headers ==="
git -C "$K" grep -n 'TIMER_TIMEOUT\|SHORT_TIMER\|LONG_TIMER' HEAD -- '*bootfail*' '*hwbootfail*' 2>/dev/null | head -30
echo
echo "=== DT: wd-bark-time / boot timer props ==="
git -C "$K" grep -rn 'wd-bark-time\|boot_timer\|bootfail-timer' HEAD -- '*.dtsi' '*.dts' 2>/dev/null | head -20
