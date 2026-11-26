#!/bin/bash
set -u
F=/var/tmp/w10sys/system/lib64/libload_policy.z.so
ls -l "$F"
echo "-- exported FUNC dynsym:"
llvm-readelf -s --dyn-syms "$F" 2>/dev/null | grep -E 'FUNC' | grep -v ' UND ' | head -20
echo "-- all dynsym:"
llvm-readelf -s --dyn-syms "$F" 2>/dev/null | head -25
echo "-- strings:"
strings -a "$F" | head -30
