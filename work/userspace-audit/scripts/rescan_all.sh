#!/bin/bash
set -u
W=/var/tmp/h7-abi-audit
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
# copy any ELF extracted after the first copy
cp -rn "$W/elf/." "$D/elf/" 2>/dev/null
echo "D elf count: $(find "$D/elf" -type f | wc -l)"
cp -rn "$W/cfg/." "$D/evidence/config-trees/" 2>/dev/null
echo "cfg copied: $(du -sh "$D/evidence/config-trees" 2>/dev/null | cut -f1)"
# rerun scanner over full D elf set
bash "$D/scripts/run_scan.sh"
echo "=== scan done ==="
