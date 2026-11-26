#!/bin/bash
set -u
K=/var/tmp/matepad11-kernel4-reference
C=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/kernel.config
echo "=== config PANIC_ON_WARN / panic / hungtask ==="
grep -nE 'CONFIG_PANIC_ON_WARN|CONFIG_PANIC_TIMEOUT|CONFIG_BUG|CONFIG_PANIC_ON_OOPS|CONFIG_HUNG_TASK|CONFIG_BOOTPARAM_HUNG_TASK|CONFIG_DETECT_HUNG_TASK|CONFIG_REBOOT_WDT|CONFIG_HW_BLACKBOX|CONFIG_DFX' "$C" | head -30
echo
echo "=== lib/bug.c around trace ==="
sed -n '170,230p' "$K/lib/bug.c"
echo
echo "=== hungtask_base.c around trace ==="
sed -n '470,520p' "$K/drivers/hungtask/hungtask_base.c" 2>/dev/null | head -60
echo
echo "=== panic_on_warn / panic sysctl handling ==="
grep -rn 'panic_on_warn' "$K/kernel" "$K/lib" "$K/drivers" --include='*.c' | head -10
