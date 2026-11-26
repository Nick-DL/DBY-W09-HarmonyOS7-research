#!/bin/bash
# Confirm init plugin load logs and selinux plugin behaviour.
set -u
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds1
echo "=== kmsg-ds: plugin / policy lines ==="
grep -a -E 'plugin|Plugin|bootDetector|selinuxadp|SELinux|policy|getenforce|init finish|StartTimer|bootfail' "$D/h7-kmsg-ds.txt" | tail -60
echo
echo "=== libselinuxadp strings ==="
strings -a "$A/elf/system/lib64/init/libselinuxadp.z.so" | head -60
echo
echo "=== libselinuxadp defined syms ==="
llvm-readelf --dyn-syms "$A/elf/system/lib64/init/libselinuxadp.z.so" 2>/dev/null | awk '$7!="UND" && ($4=="FUNC"||$4=="OBJECT") {print $8}' | head -30
