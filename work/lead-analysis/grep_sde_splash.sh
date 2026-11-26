#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== splash in techpack/display ==="
git -C "$K" grep -l 'splash' HEAD -- 'techpack/*' 2>/dev/null | head -20
echo
echo "=== splash struct/format in techpack ==="
git -C "$K" grep -n -A16 'splash_screen_info' HEAD -- 'techpack/*' 2>/dev/null | head -60
echo
echo "=== splash memory read ==="
git -C "$K" grep -n -B3 -A20 'sde_splash_parse\|splash_mem_addr\|cont_splash' HEAD -- 'techpack/display/*' 2>/dev/null | head -120
