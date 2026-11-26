#!/bin/bash
set -u
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
E=$D/elf
B=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
W=/var/tmp/h7-abi-audit
mkdir -p "$E/system/lib64/init" "$D/work-disasm"
if ! mountpoint -q "$W/mnt-system"; then mount -t erofs -o loop,ro "$B/system.img" "$W/mnt-system" 2>/dev/null; fi
echo "=== /system/lib64/init listing ==="
ls "$W/mnt-system/system/lib64/init" 2>/dev/null
echo "=== extract init plugins ==="
cp -a "$W/mnt-system/system/lib64/init/." "$E/system/lib64/init/" 2>/dev/null
echo "plugin count: $(find "$E/system/lib64/init" -type f | wc -l)"
echo
echo "=== init symbol table check ==="
readelf -sW "$E/system/bin/init" 2>/dev/null | awk 'NR>3 {print $4, $5, $8}' | grep FUNC | head -10
echo "FUNC symbols in init: $(readelf -sW "$E/system/bin/init" 2>/dev/null | awk '$4=="FUNC"' | wc -l)"
echo "FUNC symbols in init_early: $(readelf -sW "$E/ramdisk/bin/init_early" 2>/dev/null | awk '$4=="FUNC"' | wc -l)"
echo
echo "=== dump disassembly (with symbols if present) ==="
llvm-objdump -d --no-show-raw-insn "$E/system/bin/init" 2>/dev/null > "$D/work-disasm/init.dis.txt"
llvm-objdump -d --no-show-raw-insn "$E/ramdisk/bin/init_early" 2>/dev/null > "$D/work-disasm/init_early.dis.txt"
ls -la "$D/work-disasm"
echo "init dis lines: $(wc -l < "$D/work-disasm/init.dis.txt")"
echo "init_early dis lines: $(wc -l < "$D/work-disasm/init_early.dis.txt")"
