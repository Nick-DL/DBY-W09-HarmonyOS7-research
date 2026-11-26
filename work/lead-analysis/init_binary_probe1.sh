#!/bin/bash
set -u
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
INIT="$A/elf/system/bin/init"
echo "=== dynamic deps ==="
readelf -d "$INIT" 2>/dev/null | grep NEEDED
echo
echo "=== interesting path strings in init ==="
strings -a "$INIT" | grep -E '^/(dev|proc|sys|misc|vendor|chip_prod|sys_prod|cust)' | sort -u | head -80
echo
echo "=== huawei module-ish strings ==="
strings -a "$INIT" | grep -iE 'hmos_|hwbootfail|bootfail|hw_init|boot_detector|user type|userlock|eupdater' | head -60
