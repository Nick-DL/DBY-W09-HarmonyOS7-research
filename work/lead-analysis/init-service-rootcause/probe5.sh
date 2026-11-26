#!/bin/bash
set -u
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
S=$D/work/userspace-audit/scripts
O=$D/work/lead-analysis/init-service-rootcause
python3 "$S/annotate_range.py" init 0x62100 0x62c00 parsersvc > "$O/init-parseservice.ann.txt" 2>&1
wc -l "$O/init-parseservice.ann.txt"
grep -nE '; STR|; CALL|orr\s+w[0-9]+, w[0-9]+, #0x|str\s+w[0-9]+, \[x23|ldr\s+w[0-9]+, \[x23|str\s+w[0-9]+, \[x19|ldr\s+w[0-9]+, \[x19' "$O/init-parseservice.ann.txt" | head -160
