#!/bin/bash
set -u
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
INIT=$D/work/userspace-audit/elf/system/bin/init
S=$D/work/userspace-audit/scripts
O=$D/work/lead-analysis/init-service-rootcause
echo "=== init strings: prelink / misc / hvb / fstab(init.c) ==="
strings -a -t x -n 5 "$INIT" | grep -iE 'prelink|misc path|misc|init_prelinker|bootgroup|device.boot.group|fstab.required|fstab file is|Failed to get hardware' | head -40
echo
echo "=== xref strings via annotate around candidate funcs ==="
python3 "$S/annotate_range.py" init 0x6a000 0x6c000 prelink > "$O/init-prelink.ann.txt" 2>&1
grep -nE '; STR|; CALL' "$O/init-prelink.ann.txt" | head -80
