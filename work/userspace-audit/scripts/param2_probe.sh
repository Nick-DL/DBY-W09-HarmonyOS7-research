#!/bin/bash
set -u
E=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
O=$D/evidence/init-re
I=$E/system/bin/init
echo "=== InitPersistParamWorkSpace 0x848a8 ==="
llvm-objdump -d --no-show-raw-insn --start-address=0x848a8 --stop-address=0x84c00 "$I" 2>/dev/null > "$O/init-initpersistparam.txt"
grep -E 'bl\s|; STR|adrp|mov\s+x0, xzr|mov\s+w0' "$O/init-initpersistparam.txt" | head -60
echo
echo "=== ParamServerCreate 0x8aae8 ==="
llvm-objdump -d --no-show-raw-insn --start-address=0x8aae8 --stop-address=0x8adac "$I" 2>/dev/null > "$O/init-paramservercreate.txt"
grep -E 'bl\s|; STR|adrp' "$O/init-paramservercreate.txt" | head -50
echo
echo "=== OpenLogDevice 0x995a0 ==="
llvm-objdump -d --no-show-raw-insn --start-address=0x995a0 --stop-address=0x997fc "$I" 2>/dev/null > "$O/init-openlogdevice.txt"
grep -E 'bl\s|; STR|adrp|open' "$O/init-openlogdevice.txt" | head -40
echo
echo "=== strings: param persist paths /data in init ==="
strings -a -t x -n 6 "$I" | grep -iE 'persist.*param|param.*persist|/data/service|parameters|startup/param' | head -30
echo
echo "=== 0x7fbdc..0x7fe60 raw tail of InitParamService ==="
llvm-objdump -d --no-show-raw-insn --start-address=0x7fbdc --stop-address=0x7fe60 "$I" 2>/dev/null | head -120
