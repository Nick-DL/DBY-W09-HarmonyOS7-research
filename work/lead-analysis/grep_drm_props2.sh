#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== grep ACTIVE property creation in drm core ==="
git -C "$K" grep -n 'drm_property_create_range\|drm_property_create_bool\|drm_property_create_enum' HEAD -- 'drivers/gpu/drm/drm_crtc.c' 'drivers/gpu/drm/drm_atomic.c' 'drivers/gpu/drm/drm_mode_config.c' 2>/dev/null | head -30
echo
echo "=== names used for standard crtc props ==="
git -C "$K" grep -rn '"ACTIVE"' HEAD -- 'drivers/gpu/drm/' 2>/dev/null | head -10
git -C "$K" grep -rn '"MODE_ID"' HEAD -- 'drivers/gpu/drm/' 2>/dev/null | head -10
echo
echo "=== does sde_connector create input_fence? ==="
git -C "$K" grep -n 'input_fence' HEAD -- 'techpack/display/msm/sde/*.c' 2>/dev/null | head -10
