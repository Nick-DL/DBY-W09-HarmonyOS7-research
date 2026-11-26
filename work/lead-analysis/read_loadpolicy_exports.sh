#!/bin/bash
set -u
for f in /var/tmp/w10sys/system/lib64/init/libload_policy.z.so /var/tmp/w10sys/system/lib64/init/libselinux.z.so; do
  echo "############ $f"
  ls -l "$f" 2>/dev/null
  echo "-- exported FUNC (dynsym, non-UND):"
  llvm-readelf -s --dyn-syms "$f" 2>/dev/null | grep -E 'FUNC' | grep -v ' UND ' | head -40
  echo "-- strings:"
  strings -a "$f" 2>/dev/null | head -25
done
