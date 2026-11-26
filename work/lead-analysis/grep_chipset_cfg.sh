#!/bin/bash
set -u
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/evidence/config-trees
echo "=== config-tree dirs ==="
ls "$A" 2>/dev/null
echo
echo "=== grep chipset_init across all trees ==="
grep -r -l 'chipset_init' "$A" 2>/dev/null | head -20
echo
echo "=== grep 'lcd_sleep_ctrl' ==="
grep -r -l 'lcd_sleep_ctrl' "$A" 2>/dev/null | head -10
echo
echo "=== files with 'PLUGIN'/'plugins' in system-etc-init ==="
grep -r -l '"plugins"\|plugins' "$A/system-etc-init" 2>/dev/null | head -10
