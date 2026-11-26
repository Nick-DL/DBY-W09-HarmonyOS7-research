#!/bin/bash
set -u
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
F=$D/elf/ramdisk/lib64_libload_policy.z.so
echo "=== ramdisk libload_policy strings: paths/policy ==="
strings -a -n 5 "$F" | grep -iE '/system|/vendor|selinux|policy|\.cil|sepolicy|precompiled|load|context' | head -60
echo
echo "=== libload_policy dynsym ==="
readelf -sW "$F" 2>/dev/null | awk '$4=="FUNC" && $7!="UND" {print $8}' | head -20
echo
echo "=== init + init_early strings: selinux paths ==="
strings -a -n 6 "$D/elf/system/bin/init" "$D/elf/ramdisk/bin/init_early" | grep -iE '/system/etc/selinux|/vendor/etc/selinux|policy\.[0-9]+|precompiled_sepolicy|selinux/config|sepolicy' | head -20
echo
echo "=== whole image: policy files (vendor prebuild_sepolicy) from listing ==="
grep -E 'prebuild_sepolicy|precompiled_sepolicy|policy\.[0-9]+|selinux/policy' "$D/evidence/listings/vendor-full.txt" "$D/evidence/listings/system-full.txt" | head -20
echo
echo "=== libselinuxadp: full non-symbol strings (first 80) ==="
strings -a -n 5 "$D/elf/system/lib64/init/libselinuxadp.z.so" | grep -vE '^_Z|^__|^\.|GNU|register_frame' | head -80
