#!/bin/bash
set -u
S=/var/tmp/w10sys
INIT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf/system/bin/init
echo "=== init binary strings: stop_all / StopAll ==="
strings -a -t x -n 5 "$INIT" | grep -iE 'stop_all|stopAllServices|stop all|frozen|thawed|stop service' | head -20
echo
echo "=== H7 cfgs containing stop_all_services / stopAll ==="
grep -rn 'stop_all\|stopAll\|stop service\|start-stop' "$S/system/etc/init" "$S/system/etc/init.cfg" "$S/system/etc/init" 2>/dev/null | head -20
echo
echo "=== H7 cfgs containing 'stop ' commands (sample) ==="
grep -rn '"stop ' "$S/system/etc/init" "$S/system/etc/init.cfg" 2>/dev/null | head -30
echo
echo "=== init.cfg jobs list (names) ==="
grep -nE '"name"\s*:' "$S/system/etc/init.cfg" | head -40
echo
echo "=== vendor init.KirinT93B.cfg: stop/disabled ==="
grep -nE 'stop_all|StopAll|"stop |disabled' /var/tmp/w10mnt-vendor/etc/init.KirinT93B.cfg 2>/dev/null | head -20
echo
echo "=== chip_prod/prod cfgs stop_all ==="
grep -rn 'stop_all\|StopAll' /var/tmp/w10mnt-chip_prod/etc /var/tmp/w10mnt-sys_prod/etc /var/tmp/w10mnt-vendor/etc 2>/dev/null | head -20
