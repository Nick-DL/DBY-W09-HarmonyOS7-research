#!/bin/bash
set -u
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf/system/bin/init
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis
# locate code that references string at 0xa836: search objdump for the add immediate / adrp page
objdump -d "$A" > /tmp/init_disasm.txt 2>/dev/null || llvm-objdump -d "$A" > /tmp/init_disasm.txt 2>/dev/null
wc -l /tmp/init_disasm.txt
grep -n '#0x836' /tmp/init_disasm.txt | head -10
echo "---- adrp page a8000 ----"
grep -n 'adrp.*0xa8000' /tmp/init_disasm.txt | head -10
