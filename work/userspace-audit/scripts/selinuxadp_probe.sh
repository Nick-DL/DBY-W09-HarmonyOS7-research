#!/bin/bash
set -u
E=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
O=$D/evidence/init-re
echo "=== libselinuxadp policy paths & commands ==="
strings -a -t x -n 5 "$E/system/lib64/init/libselinuxadp.z.so" | grep -iE 'selinux|policy|preload|loadSelinux|/system|/vendor|\.cil|policy\.[0-9]|precompiled|setfilecon|file_contexts|/sys/fs' | head -80
echo
echo "=== libselinuxadp symbols (defined) ==="
readelf -sW "$E/system/lib64/init/libselinuxadp.z.so" 2>/dev/null | awk '$4=="FUNC" && $7!="UND" {print $8}' | head -30
echo
echo "=== libselinuxadp error strings ==="
strings -a -n 6 "$E/system/lib64/init/libselinuxadp.z.so" | grep -iE 'fail|error|reboot|exit' | head -40
echo
echo "=== init strings: selinux policy paths (whole init) ==="
strings -a -n 6 "$E/system/bin/init" | grep -iE 'policy|\.cil|file_contexts|precompiled_sepolicy|selinux_static|/system/etc/selinux' | head -40
echo
echo "=== /system/etc/selinux listing (from task-3 evidence) ==="
grep -E 'selinux' "$D/evidence/listings/system-full.txt" | head -20
