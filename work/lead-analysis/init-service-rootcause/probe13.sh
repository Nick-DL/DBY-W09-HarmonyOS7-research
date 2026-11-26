#!/bin/bash
set -u
INIT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf/system/bin/init
echo "=== 0x5a5c0-0x5a700 ==="
llvm-objdump -d --no-show-raw-insn --start-address=0x5a5c0 --stop-address=0x5a700 "$INIT" 2>/dev/null
echo "=== 0x5b500-0x5b640 ==="
llvm-objdump -d --no-show-raw-insn --start-address=0x5b500 --stop-address=0x5b640 "$INIT" 2>/dev/null
echo "=== command registration table around stopAllServices string usage ==="
strings -a -t x -n 5 "$INIT" | grep -nE 'stopAllServices|stop_all' 
