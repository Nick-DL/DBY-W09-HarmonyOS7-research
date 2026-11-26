#!/bin/bash
set -u
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
S=$D/scripts
echo "############ InitPersistParamWorkSpace 0x848a8-0x84c00"
python3 $S/annotate_range.py init 0x848a8 0x84c00 persist | head -120
echo
echo "############ fstab path builder 0x70d24-0x71100"
python3 $S/annotate_range.py init 0x70d24 0x71100 fstab | head -140
echo
echo "############ init_early: StartSecondStageInit region 0x23a00-0x23f00"
python3 $S/annotate_range.py init_early 0x23a00 0x23f00 secondstage | head -160
echo
echo "############ init_early entry point & main"
readelf -h "$D/elf/ramdisk/bin/init_early" | grep -i entry
llvm-objdump -d --no-show-raw-insn --start-address=0x27000 --stop-address=0x27100 "$D/elf/ramdisk/bin/init_early" 2>/dev/null | head -40
echo
echo "############ init_early: abort/exit call sites"
llvm-objdump -d --no-show-raw-insn "$D/elf/ramdisk/bin/init_early" 2>/dev/null | grep -nE 'bl.*<(abort|exit|_exit)@plt>' | head -20
echo
echo "############ init: abort/exit call sites"
llvm-objdump -d --no-show-raw-insn "$D/elf/system/bin/init" 2>/dev/null | grep -nE 'bl.*<(abort|exit|_exit)@plt>' | head -20
