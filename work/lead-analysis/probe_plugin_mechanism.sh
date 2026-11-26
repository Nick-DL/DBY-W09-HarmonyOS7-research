#!/bin/bash
# Inspect init plugin mechanism: init.cfg plugins list, plugin .so exports.
set -u
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
echo "=== init.cfg (head 80) ==="
head -80 "$A/evidence/config-trees/system-etc-init.cfg" 2>/dev/null
echo
echo "=== plugins dir listing ==="
ls -l "$A/elf/system/lib64/init/" 2>/dev/null
echo
echo "=== bootDetector dyn syms (exported, demangled short) ==="
L="$A/elf/system/lib64/init/libinit_bootDetector.z.so"
llvm-readelf --dyn-syms "$L" 2>/dev/null | grep -E 'FUNC|OBJECT' | awk '{print $8}' | grep -v '^$' | head -80
echo
echo "=== init binary strings mentioning libinit_ ==="
strings -a /var/tmp/w10rd/system/bin/init | grep -E 'libinit_|plugin' | head -40
