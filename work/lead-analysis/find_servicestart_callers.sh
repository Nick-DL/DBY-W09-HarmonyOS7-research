#!/bin/bash
set -u
A=/var/tmp/w10sys/system/bin/init
OUT=/tmp/init_full_disasm.txt
if [ ! -f "$OUT" ]; then
  llvm-objdump -d "$A" > "$OUT" 2>/dev/null || true
fi
echo "=== callers of ServiceStart 0x5d2f0 ==="
grep -n -B1 -A1 'bl\s*0x5d2f0' "$OUT" | head -60
