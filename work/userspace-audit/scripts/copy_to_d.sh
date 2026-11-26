#!/bin/bash
set -u
WORK=/var/tmp/h7-abi-audit
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
mkdir -p "$D/evidence/listings" "$D/elf"
cp -f "$WORK/extract.log" "$D/evidence/" 2>/dev/null
cp -f "$WORK/evidence/listings/"*.txt "$D/evidence/listings/" 2>/dev/null
cp -rf "$WORK/elf/." "$D/elf/" 2>/dev/null
echo "=== copied ==="
du -sh "$D/evidence" "$D/elf"
find "$D/elf" -type f | wc -l
find "$D/evidence/listings" -type f -exec ls -l {} \;
