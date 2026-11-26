#!/bin/bash
set -u
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
INIT="$A/elf/system/bin/init"
echo "=== ALL /dev paths ==="
strings -a "$INIT" | grep -E '^/dev' | sort -u
echo
echo "=== PMIC/SPMI/I2C/watchdog-ish strings ==="
strings -a "$INIT" | grep -iE 'pmic|spmi|i2c|hi6|hisi|hisi_|watchdog|wdt|reset|poweroff|power_off|shutdown|wkup|wakeup|gpio' | head -60
echo
echo "=== misc partition handling ==="
strings -a "$INIT" | grep -iE 'misc|bootpartition|boot_partition' | head -30
