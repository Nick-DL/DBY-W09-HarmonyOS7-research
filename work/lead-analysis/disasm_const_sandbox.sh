#!/bin/bash
set -u
A=/var/tmp/w10sys/system/bin/init
echo "=== disasm around const.sandbox xref 0x578f0..0x57b40 ==="
llvm-objdump -d --start-address=0x578d0 --stop-address=0x57b60 "$A" 2>/dev/null | head -150
echo
echo "=== strings referenced: 0x7330 area content ==="
llvm-objdump -s --start-address=0x7310 --stop-address=0x7360 "$A" 2>/dev/null | head -10
