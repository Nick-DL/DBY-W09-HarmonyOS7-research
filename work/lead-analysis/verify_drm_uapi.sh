#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
git -C "$K" show HEAD:include/uapi/drm/drm.h 2>/dev/null | grep -n 'DRM_IOCTL_MODE_GETPROPERTY\|DRM_IOCTL_MODE_GETPLANERESOURCES\|DRM_IOCTL_MODE_GETPLANE\b\|DRM_IOCTL_MODE_OBJ_GETPROPERTIES\|DRM_IOCTL_MODE_ATOMIC\|DRM_IOCTL_MODE_CREATEPROPBLOB\|DRM_IOCTL_SET_MASTER\|DRM_IOCTL_MODE_PAGE_FLIP' | head -20
echo
echo "=== struct drm_mode_obj_get_properties ==="
git -C "$K" show HEAD:include/uapi/drm/drm_mode.h 2>/dev/null | sed -n '/struct drm_mode_obj_get_properties/,/};/p'
echo "=== struct drm_mode_atomic ==="
git -C "$K" show HEAD:include/uapi/drm/drm_mode.h 2>/dev/null | sed -n '/struct drm_mode_atomic {/,/};/p'
echo "=== struct drm_mode_create_blob ==="
git -C "$K" show HEAD:include/uapi/drm/drm_mode.h 2>/dev/null | sed -n '/struct drm_mode_create_blob/,/};/p'
echo "=== struct drm_mode_get_plane_res ==="
git -C "$K" show HEAD:include/uapi/drm/drm_mode.h 2>/dev/null | sed -n '/struct drm_mode_get_plane_res/,/};/p'
echo "=== struct drm_mode_get_plane ==="
git -C "$K" show HEAD:include/uapi/drm/drm_mode.h 2>/dev/null | sed -n '/struct drm_mode_get_plane {/,/};/p'
echo "=== struct drm_mode_get_property ==="
git -C "$K" show HEAD:include/uapi/drm/drm_mode.h 2>/dev/null | sed -n '/struct drm_mode_get_property/,/};/p'
