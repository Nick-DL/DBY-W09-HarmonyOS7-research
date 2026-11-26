#!/bin/bash
set -u
K=/var/tmp/matepad11-kernel4-reference
echo "=== kernel blackbox sreason strings ==="
grep -rn 'sreason_str set start\|sreason_str have set\|sreason_str set undefine_cmd\|set undefine_cmd' "$K/drivers/blackbox" 2>/dev/null | head -10
echo "=== blackbox device/sysfs interface ==="
grep -rn 'DEVICE_ATTR\|device_attribute\|misc_register\|cdev_add\|proc_create\|sysfs' "$K/drivers/blackbox/blackbox_core.c" 2>/dev/null | head -30
echo "=== who calls sreason set? search whole kernel ==="
grep -rln 'sreason_str' "$K" --include='*.c' --include='*.h' 2>/dev/null | head
echo "=== blackbox Kconfig / config ==="
cat "$K/drivers/blackbox/Kconfig" 2>/dev/null | head -40
grep -n 'CONFIG_BLACKBOX' /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/kernel.config
echo
echo "=== reference: InitParamService ==="
R=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/openharmony-init-reference
grep -rn 'InitParamService' "$R" --include='*.c' --include='*.h' | head -10
echo "=== reference: SystemInit/SystemExecuteRcs/SystemConfig/SystemRun ==="
grep -rn 'void SystemInit\|void SystemExecuteRcs\|void SystemConfig\|void SystemRun\|SystemPrepare' "$R" --include='*.c' | head -10
