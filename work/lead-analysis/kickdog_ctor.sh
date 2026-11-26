#!/bin/bash
set -u
L=/var/tmp/w10sys/system/lib64/init/autorun/libkickdog.z.so
echo "=== init_array ==="
llvm-readelf -x .init_array "$L" 2>/dev/null | head -10
echo "=== sections ==="
llvm-readelf -S "$L" 2>/dev/null | grep -E 'init|text|rodata' | head -10
echo "=== disassemble _init / constructor candidates ==="
for addr in $(llvm-readelf -x .init_array "$L" 2>/dev/null | grep -oE '0x[0-9a-f]{6,}' | head -3); do
  echo "--- init_array entry $addr"
  start=$((addr))
  llvm-objdump -d --no-show-raw-insn --start-address=$start --stop-address=$((start+0x160)) "$L" 2>/dev/null | head -80
done
