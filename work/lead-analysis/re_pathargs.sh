#!/bin/bash
set -u
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf/system/bin/init
echo "=== pathArgs invalid strings in init ==="
strings -a -t x "$A" | grep -i 'pathArgs invalid\|IsServiceInvalid\|ServiceStart' | head -20
echo
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis
python3 xref_disasm.py "$A" 'pathArgs invalid' 0x140 2>&1 | head -120
