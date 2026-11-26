#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-src
echo "=== kernel source: 'invalid stage' / boot stage validation ==="
git -C "$K" grep -n 'invalid stage' HEAD 2>/dev/null | head -10
echo
echo "=== bootfail stage enum values ==="
git -C "$K" grep -n -A25 'enum boot_stage' HEAD -- '*bootfail*' 2>/dev/null | head -50
echo
echo "=== ioctl_stage / set_boot_stage implementation ==="
git -C "$K" grep -n -B3 -A40 'case BF_IOCTL_SET_BOOT_STAGE\|ioctl_stage' HEAD -- '*bootfail*' 2>/dev/null | head -80
echo
echo "=== resume_boot_timer / ioctl timer timeout ==="
sed -n '1,120p' "$OUT/bootfail_timer.c" 2>/dev/null | head -120
