#!/bin/bash
# Inspect init plugin ABI: exported symbols of plugins + init strings.
set -u
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
INIT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-selected/system_system_bin_init
echo "=== init references to libinit_ / plugin ==="
strings -a "$INIT" | grep -E 'libinit_|libbootchart|libeventmodule|libudid|libselinuxadp|\.z\.so' | head -40
echo
echo "=== defined (global) dynsyms of libinit_context.z.so ==="
llvm-readelf --dyn-syms "$A/elf/system/lib64/init/libinit_context.z.so" 2>/dev/null | awk '$7!="UND" && $4=="FUNC" {print $8}' | head -30
echo
echo "=== defined dynsyms of libbootchart.z.so ==="
llvm-readelf --dyn-syms "$A/elf/system/lib64/init/libbootchart.z.so" 2>/dev/null | awk '$7!="UND" && $4=="FUNC" {print $8}' | head -30
echo
echo "=== defined dynsyms of libinit_bootDetector.z.so ==="
llvm-readelf --dyn-syms "$A/elf/system/lib64/init/libinit_bootDetector.z.so" 2>/dev/null | awk '$7!="UND" && ($4=="FUNC"||$4=="OBJECT") {print $8}' | head -40
echo
echo "=== bootDetector 'plugin' strings ==="
strings -a "$A/elf/system/lib64/init/libinit_bootDetector.z.so" | grep -iE 'plugin|libinit|register|hook' | head -30
