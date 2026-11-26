#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== files mentioning boot_partition ==="
git -C "$K" grep -l 'boot_partition' HEAD 2>/dev/null | head -15
echo
echo "=== files with 'boot_partition' device/class registration ==="
git -C "$K" grep -n 'boot_partition' HEAD -- '*.c' '*.h' 2>/dev/null | head -30
