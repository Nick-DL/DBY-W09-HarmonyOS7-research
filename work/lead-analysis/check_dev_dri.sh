#!/bin/bash
set -u
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
echo "=== devtmpfs / dev mounts in preinit ==="
grep -n 'devtmpfs' "$H/h7_preinit_v70.c" | head -5
grep -n 'mount_retry("/dev\|mount_retry("dev' "$H/h7_preinit_v70.c" | head -10
echo
echo "=== /dev/dri node creation ==="
grep -n 'dri' "$H/h7_preinit_v70.c" | head -10
echo
echo "=== fb code DRM node path ==="
grep -n 'dri/card\|card0\|renderD' "$H"/fb_screen.h "$H"/fb_legacy_drm.h "$H"/drm_legacy_section.h 2>/dev/null | head -10
