#!/bin/bash
set -u
E=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
O=$D/evidence/init-re
W=/var/tmp/h7-abi-audit
B=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
if ! mountpoint -q "$W/mnt-system"; then mount -t erofs -o loop,ro "$B/system.img" "$W/mnt-system" 2>/dev/null; fi
echo "=== search whole system image (lib+bin) for DEFINED InitParamWorkSpace ==="
for f in $(find "$W/mnt-system/system/lib" "$W/mnt-system/system/lib64" "$W/mnt-system/system/bin" -type f 2>/dev/null); do
  if readelf -sW "$f" 2>/dev/null | grep -E 'InitParamWorkSpace' | grep -qv ' UND '; then
    echo "HIT $f"
    readelf -sW "$f" 2>/dev/null | grep 'InitParamWorkSpace'
  fi
done
echo
echo "=== check libc (ld-musl) ==="
readelf -sW "$E/system/lib/ld-musl-aarch64.so.1" | grep -E 'InitParamWorkSpace|GetParamWorkSpace' | head
echo
echo "=== SystemInit 0x50630 ==="
llvm-objdump -d --no-show-raw-insn --start-address=0x50630 --stop-address=0x50cc0 "$E/system/bin/init" > "$O/init-systeminit.txt" 2>/dev/null
grep -E 'bl\s|; STR|adrp' "$O/init-systeminit.txt" | head -80
echo
echo "=== SystemExecuteRcs 0x4f730 ==="
llvm-objdump -d --no-show-raw-insn --start-address=0x4f730 --stop-address=0x4f8c0 "$E/system/bin/init" > "$O/init-systemexecutercs.txt" 2>/dev/null
head -100 "$O/init-systemexecutercs.txt"
echo
echo "=== SystemRun 0x516b4 ==="
llvm-objdump -d --no-show-raw-insn --start-address=0x516b4 --stop-address=0x517f0 "$E/system/bin/init" 2>/dev/null
