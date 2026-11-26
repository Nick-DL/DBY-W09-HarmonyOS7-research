#!/bin/bash
set -u
E=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf
L=$E/system/lib/ld-musl-aarch64.so.1
echo "=== file ==="
file "$L" "$E/system/bin/init" "$E/system/bin/hdf_devmgr"
echo "=== readelf -h libc ==="
readelf -h "$L" | head -25
echo "=== llvm-objdump sample around first svc ==="
llvm-objdump -d --no-show-raw-insn "$L" 2>/dev/null | grep -n -m 3 -A2 -B6 'svc' | head -60
echo "=== objdump text size ==="
llvm-objdump -d --no-show-raw-insn "$L" 2>/dev/null | wc -l
