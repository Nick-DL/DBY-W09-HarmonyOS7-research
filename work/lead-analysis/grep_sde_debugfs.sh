#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== fb_kmap / misr / debugfs entries in sde ==="
git -C "$K" grep -n 'fb_kmap\|misr_data\|DEBUGFS' HEAD -- 'techpack/display/msm/sde/*.c' 2>/dev/null | head -30
echo
echo "=== crtc status prints (mixer widths) ==="
git -C "$K" grep -n -B4 -A20 'mixer:%d ctl:%d width:%d' HEAD -- 'techpack/display/msm/sde/*.c' 2>/dev/null | head -40
echo
echo "=== frame done timeout / underflow messages ==="
git -C "$K" grep -n 'frame done timeout\|underflow\|Watchdog' HEAD -- 'techpack/display/msm/sde/*.c' 'techpack/display/msm/*.c' 2>/dev/null | head -20
