#!/bin/bash
set -u
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
INIT=$D/work/userspace-audit/elf/system/bin/init
S=$D/work/userspace-audit/scripts
O=$D/work/lead-analysis/init-service-rootcause
{
echo "######## 0x60040 function head 0x60040-0x60200"
llvm-objdump -d --no-show-raw-insn --start-address=0x60040 --stop-address=0x60200 "$INIT" 2>/dev/null
echo "######## attr ops 0x605e0-0x60760"
llvm-objdump -d --no-show-raw-insn --start-address=0x605e0 --stop-address=0x60760 "$INIT" 2>/dev/null
echo "######## ParseService core 0x62580-0x62760"
llvm-objdump -d --no-show-raw-insn --start-address=0x62580 --stop-address=0x62760 "$INIT" 2>/dev/null
} > "$O/init-parse2-raw.txt"
wc -l "$O/init-parse2-raw.txt"
