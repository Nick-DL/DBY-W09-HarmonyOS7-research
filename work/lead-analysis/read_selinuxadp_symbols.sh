#!/bin/bash
set -u
F=/var/tmp/w10sys/system/lib64/init/libselinuxadp.z.so
echo "=== exported FUNC symbols ==="
llvm-readelf -s "$F" 2>/dev/null | grep -E 'FUNC' | grep -v 'UND' | head -30
echo
echo "=== dynamic symbols (global) ==="
llvm-readelf -s --dyn-syms "$F" 2>/dev/null | head -30
echo
echo "=== strings around plugin entry ==="
strings -a "$F" | head -40
