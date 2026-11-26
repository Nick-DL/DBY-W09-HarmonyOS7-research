#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== msm drm fbdev files ==="
git -C "$K" ls-tree -r --name-only HEAD 2>/dev/null | grep -E 'msm_fbdev|drm_fbdev|fbdev' | head -20
echo
echo "=== pan_display / fb_ops in msm fbdev ==="
git -C "$K" grep -n 'pan_display\|msm_fbdev\|drm_fbdev_generic' HEAD -- 'drivers/gpu/drm/msm/*' 2>/dev/null | head -20
echo
echo "=== config: FB_DEFERRED_IO / DRM_FBDEV ==="
git -C "$K" grep -n 'CONFIG_FB_DEFERRED_IO\|CONFIG_DRM_FBDEV_EMULATION\|CONFIG_DRM_FBDEV_OVERALLOC' HEAD -- 'arch/arm64/configs/*' 'drivers/gpu/drm/Kconfig' 2>/dev/null | head -10
