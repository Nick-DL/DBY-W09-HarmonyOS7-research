#!/bin/bash
set -u
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
echo "== elf =="; ls "$A/elf" 2>/dev/null
echo "== elf/system =="; ls "$A/elf/system" 2>/dev/null | head -20
echo "== elf/ramdisk =="; ls "$A/elf/ramdisk" 2>/dev/null | head -20
echo "== find init binaries =="
find "$A" -name 'init' -o -name 'ld-musl*' 2>/dev/null | head -10
echo "== donor system.img local? =="
ls -l /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base/ 2>/dev/null
