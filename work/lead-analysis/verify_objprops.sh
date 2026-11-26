#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== DRM_MODE_OBJECT constants ==="
git -C "$K" show HEAD:include/uapi/drm/drm_mode.h 2>/dev/null | grep -n 'DRM_MODE_OBJECT_' | head -20
echo
echo "=== drm_mode_obj_get_properties implementation ==="
git -C "$K" grep -n -A40 'int drm_mode_obj_get_properties_ioctl' HEAD -- 'drivers/gpu/drm/drm_mode_object.c' 2>/dev/null | head -60
echo
echo "=== standard crtc props creation ==="
git -C "$K" show HEAD:drivers/gpu/drm/drm_crtc.c 2>/dev/null | grep -n -B2 -A12 'active_property\|"ACTIVE"' | head -40
