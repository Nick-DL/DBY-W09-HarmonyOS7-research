#!/bin/bash
set -u
echo "=== donor system/bin/init sha256 ==="
sha256sum /var/tmp/w10sys/system/bin/init
echo "=== local extracted copy sha256 ==="
sha256sum /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf/system/bin/init
echo "=== ds68 hashes.txt ==="
cat /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/candidate-h7-ds68/hashes.txt
echo "=== w10 system.img sha256 (from earlier evidence) ==="
grep -r '62ec83a3' /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/evidence/ -l 2>/dev/null | head -3
echo "=== h7 init binary build-id / note ==="
readelf -n /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf/system/bin/init | head -20
