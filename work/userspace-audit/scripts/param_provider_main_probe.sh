#!/bin/bash
set -u
E=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
W=/var/tmp/h7-abi-audit
O=$D/evidence/init-re
B=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
if ! mountpoint -q "$W/mnt-system"; then mount -t erofs -o loop,ro "$B/system.img" "$W/mnt-system" 2>/dev/null; fi
S=$W/mnt-system
echo "=== NEEDED of libbegetutil ==="
readelf -d "$E/system/lib64/chipset-sdk-sp/libbegetutil.z.so" | grep NEEDED
echo
echo "=== find libs defining InitParamWorkSpace (whole system image, by filename scan) ==="
for f in $(find "$S/system/lib64" -maxdepth 2 -type f -name '*.so' 2>/dev/null); do
  if readelf -sW "$f" 2>/dev/null | grep -qE 'InitParamWorkSpace *$|InitParamWorkSpace@@'; then
    echo "HIT $f"
    readelf -sW "$f" 2>/dev/null | grep -E 'InitParamWorkSpace'
    cp -f "$f" "$E/system/lib64/full/" 2>/dev/null
  fi
done
echo
echo "=== also check param-related lib names ==="
find "$S/system/lib64" "$S/system/lib64/platformsdk" "$S/system/lib64/chipset-sdk-sp" -maxdepth 1 -name '*param*' -o -maxdepth 1 -name '*beget*' 2>/dev/null | head -20
echo
echo "=== init main (0x64c80) ==="
llvm-objdump -d --no-show-raw-insn --start-address=0x64c80 --stop-address=0x65200 "$E/system/bin/init" > "$O/init-main-raw.txt" 2>/dev/null
grep -nE 'bl\s|adrp|add\s+x[0-9]+, x[0-9]+, #0x' "$O/init-main-raw.txt" | head -60
echo
echo "=== func 0x5883c (called by ExecReboot with \"init/reboot\") ==="
llvm-objdump -d --no-show-raw-insn --start-address=0x5883c --stop-address=0x58a60 "$E/system/bin/init" > "$O/init-func-5883c.txt" 2>/dev/null
head -120 "$O/init-func-5883c.txt"
echo
echo "=== func 0x51bb4 (PluginExecCmdByName?) ==="
llvm-objdump -d --no-show-raw-insn --start-address=0x51bb4 --stop-address=0x51d70 "$E/system/bin/init" > "$O/init-func-51bb4.txt" 2>/dev/null
head -160 "$O/init-func-51bb4.txt"
