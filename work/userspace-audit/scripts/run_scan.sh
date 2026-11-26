#!/bin/bash
set -u
E=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf
cd "$E"
mapfile -t FILES < <(find . -type f -printf '%p\n' | sed 's|^\./||' | sort)
mkdir -p /var/tmp/h7-abi-audit/syscall /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/evidence/syscall
echo "scanning ${#FILES[@]} files"
cd "$E"
python3 /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/scripts/scan_syscalls.py $(printf '%s\n' "${FILES[@]}" | sed "s|^|$E/|" | tr '\n' ' ') > /var/tmp/h7-abi-audit/syscall/summary.txt 2>/var/tmp/h7-abi-audit/syscall/errors.txt
echo "exit=$?"
head -5 /var/tmp/h7-abi-audit/syscall/errors.txt
cp -f /var/tmp/h7-abi-audit/syscall/summary.txt /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/evidence/syscall-summary.txt
mkdir -p /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/evidence/syscall
cp -f /var/tmp/h7-abi-audit/syscall/*.json /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/evidence/syscall/
echo "=== summary ==="
cat /var/tmp/h7-abi-audit/syscall/summary.txt
