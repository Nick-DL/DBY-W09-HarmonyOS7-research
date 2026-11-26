#!/bin/bash
L=/var/tmp/w10sys/system/lib64/init/libselinuxadp.z.so
echo "=== LoadPolicy symbol info ==="
readelf -Ws "$L" 2>/dev/null | grep -E 'LoadPolicy|StartupLog|Restorecon' 
echo
echo "=== disassembler availability ==="
which llvm-objdump objdump aarch64-linux-gnu-objdump 2>/dev/null
echo
echo "=== disassemble LoadPolicy (llvm-objdump) ==="
LLVM=$(which llvm-objdump 2>/dev/null || true)
if [ -n "$LLVM" ]; then
  "$LLVM" -d --no-show-raw-insn --symbolize-operands=false "$L" 2>/dev/null | grep -A20 '<.*LoadPolicy' | head -40
else
  echo "no llvm-objdump"
fi
