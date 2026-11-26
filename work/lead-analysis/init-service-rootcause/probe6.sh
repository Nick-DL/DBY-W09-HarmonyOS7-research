#!/bin/bash
set -u
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
INIT=$D/work/userspace-audit/elf/system/bin/init
S=$D/work/userspace-audit/scripts
O=$D/work/lead-analysis/init-service-rootcause
python3 "$S/annotate_range.py" init 0x5d2f0 0x5d5d0 servicestart > "$O/init-servicestart.ann.txt" 2>&1
cat "$O/init-servicestart.ann.txt"
