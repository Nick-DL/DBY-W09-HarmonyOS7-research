#!/bin/bash
set -u
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
INIT=$D/work/userspace-audit/elf/system/bin/init
O=$D/work/lead-analysis/init-service-rootcause
{
echo "######## 0x63a80-0x63c20"
llvm-objdump -d --no-show-raw-insn --start-address=0x63a80 --stop-address=0x63c20 "$INIT" 2>/dev/null
echo "######## 0x63200-0x63a80 head of function containing it"
llvm-objdump -d --no-show-raw-insn --start-address=0x63200 --stop-address=0x63400 "$INIT" 2>/dev/null
} > "$O/init-63b50-raw.txt"
wc -l "$O/init-63b50-raw.txt"
cat "$O/init-63b50-raw.txt"
