#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== splash related source files ==="
git -C "$K" grep -l 'cont_splash\|splash_mem\|splash_screen' HEAD 2>/dev/null | head -20
echo
echo "=== SMEM splash screen info struct ==="
git -C "$K" grep -n -A20 'struct splash_screen_info' HEAD -- '*.h' 2>/dev/null | head -40
echo
echo "=== splash format defines ==="
git -C "$K" grep -n 'SPLASH_IMAGE_FORMAT\|splash_image_width\|splash_screen_info' HEAD 2>/dev/null | head -20
echo
echo "=== DT cont_splash nodes ==="
git -C "$K" grep -n -A6 'cont_splash_region' HEAD -- '*.dtsi' 2>/dev/null | head -30
