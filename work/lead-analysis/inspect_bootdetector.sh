#!/bin/bash
set -u
echo "=== find stub_bootdetector in project ==="
find /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work -name '*bootdetector*' 2>/dev/null | head -20
echo
echo "=== real libinit_bootDetector: undefined imports ==="
F=/var/tmp/w10sys/system/lib64/init/libinit_bootDetector.z.so
llvm-readelf -s --dyn-syms "$F" 2>/dev/null | grep -E ' UND ' | awk '{print $8}' | head -40
echo
echo "=== real libinit_bootDetector: exported funcs ==="
llvm-readelf -s --dyn-syms "$F" 2>/dev/null | grep -E 'FUNC' | grep -v ' UND ' | head -20
echo
echo "=== strings mentioning hook/parse/service ==="
strings -a "$F" | grep -a -i -E 'hook|parse|service|bootdetect|critical|ondemand' | head -30
