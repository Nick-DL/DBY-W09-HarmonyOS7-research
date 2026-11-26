#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== splash references in drm/msm ==="
git -C "$K" grep -n 'splash' HEAD -- 'drivers/gpu/drm/msm/*' 2>/dev/null | head -40
echo
echo "=== sde splash read code (look for width/height/format) ==="
git -C "$K" grep -n -B2 -A18 'sde_splash\|splash_mem\|SPLASH' HEAD -- 'drivers/gpu/drm/msm/sde/*' 2>/dev/null | head -120
