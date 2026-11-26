#!/bin/bash
set -u
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
S=$D/work/userspace-audit/scripts
O=$D/work/lead-analysis/init-service-rootcause
python3 "$S/annotate_range.py" init 0x8a380 0x8a760 parsecfg > "$O/init-parsecfg.ann.txt" 2>&1
cat "$O/init-parsecfg.ann.txt"
