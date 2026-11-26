#!/bin/bash
set -u
L=/var/tmp/w10sys/system/lib64/init/autorun/libkickdog.z.so
echo "=== 0x7c7c (init_array[0]) ==="
llvm-objdump -d --no-show-raw-insn --start-address=0x7c7c --stop-address=0x7e00 "$L" 2>/dev/null | head -100
echo
echo "=== 0x7dd8 (init_array[1]) ==="
llvm-objdump -d --no-show-raw-insn --start-address=0x7d80 --stop-address=0x7ea8 "$L" 2>/dev/null | head -90
