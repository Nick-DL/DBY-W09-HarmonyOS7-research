#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-src
git -C "$K" show HEAD:drivers/staging/android/hwlogger/hw_reboot_wdt.c > "$OUT/hw_reboot_wdt.c" 2>/dev/null
wc -l "$OUT/hw_reboot_wdt.c"
cat "$OUT/hw_reboot_wdt.c"
