#!/bin/bash
set -u
R=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/openharmony-init-reference
K=/var/tmp/matepad11-kernel4-reference
E=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
O=$D/evidence/init-re
echo "=== reference init_firststage.c 160-270 ==="
sed -n '160,270p' "$R/services/init/standard/init_firststage.c"
echo
echo "=== reference MainStage flow for fstab: init_cmds DoMountFstabFileSp ==="
sed -n '350,395p' "$R/services/init/standard/init_cmds.c"
echo
echo "=== msm-poweroff.c machine restart trace region 580-660 ==="
sed -n '580,660p' "$K/drivers/power/reset/msm-poweroff.c"
echo
echo "=== librebootmodule: strings around DoRebootPanic / rescue ==="
strings -a -t x -n 5 "$E/system/lib64/init/reboot/librebootmodule.z.so" | grep -nE 'Don.t panic|resuce|panic|poweroff_reason|reboot|STARTUP|DoReboot' | head -40
echo
echo "=== librebootmodule dynsym defined FUNC ==="
readelf -sW "$E/system/lib64/init/reboot/librebootmodule.z.so" | awk '$4=="FUNC" && $7!="UND" {print $2, $8}' | head -30
echo
echo "=== init_early main: entry 0x21000, find main arg ==="
llvm-objdump -d --no-show-raw-insn --start-address=0x21000 --stop-address=0x210a0 "$E/ramdisk/bin/init_early" 2>/dev/null
