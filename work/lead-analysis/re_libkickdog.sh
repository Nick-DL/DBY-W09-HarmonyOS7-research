#!/bin/bash
set -u
L=/var/tmp/w10sys/system/lib64/init/autorun/libkickdog.z.so
echo "=== dynsyms ==="
llvm-readelf --dyn-syms "$L" 2>/dev/null | grep -E 'FUNC' | awk '{print $8}' | grep -v '^$' | head -40
echo
echo "=== disassemble symbols if present ==="
llvm-objdump -d --no-show-raw-insn "$L" 2>/dev/null | grep -A2 -E '<InstallInitWatchdog>|<KickInitWatchdog>|<RegisterWatchdogSignalHandler>' | head -20
echo
echo "=== xrefs to /proc/sys/hguard/user_list ==="
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis && python3 xref_disasm.py "$L" '/proc/sys/hguard/user_list' 0x100 2>&1 | head -80
