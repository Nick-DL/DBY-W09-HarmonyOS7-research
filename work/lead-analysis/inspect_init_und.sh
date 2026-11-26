#!/bin/bash
set -u
A=/var/tmp/w10sys/system/bin/init
echo "=== all init UND symbols (dynsym, sorted) ==="
llvm-readelf -s --dyn-syms "$A" 2>/dev/null | grep -E ' UND ' | awk '{print $8}' | sort | head -120
echo
echo "=== libs exporting/importing setexeccon in /system/lib64 ==="
grep -r -l 'setexeccon' /var/tmp/w10sys/system/lib64 2>/dev/null | head -10
