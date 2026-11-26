#!/bin/bash
# Final evidence collection for the gap table / bootability report.
set -u
S=/var/tmp/matepad11-kernel4-h7src
P=/var/tmp/matepad11-kernel4-h7pristine
E=/var/tmp/wki-probe/h7-etc
echo '=== techpack/display/Makefile head ==='
head -20 "$S/techpack/display/Makefile" 2>/dev/null
echo '=== techpack/display Kconfig ==='
find "$S/techpack/display" -maxdepth 2 -name 'Kconfig' | head -3
grep -rn 'config ' "$S/techpack/display"/*/Kconfig 2>/dev/null | head -10
echo '=== grep DRM_MSM in techpack ==='
grep -rn 'DRM_MSM' "$S/techpack/display/Makefile" "$S/techpack/display/msm/Makefile" 2>/dev/null | head
echo '=== techpack conf files (Huawei autoconf) ==='
ls "$S/techpack/display/config/" 2>/dev/null | head; grep -rn 'DRM_MSM' "$S/techpack/display/config/" 2>/dev/null | head -5
echo '=== display driver drm file presence ==='
ls "$S/techpack/display/msm/msm_drv.c" "$S/techpack/display/msm/msm_mdp.c" 2>/dev/null
echo '=== binder legacy registration ==='
grep -n -B2 -A8 'CONFIG_ANDROID_BINDERFS' "$S/drivers/android/binder.c" | head -40
echo '=== fsverity require_signatures sysctl ==='
sed -n '108,128p' "$S/fs/verity/signature.c"
echo '=== H7/etc composer_host service definitions ==='
grep -rn -B2 -A10 '"name" *: *"composer_host"' "$E" 2>/dev/null | head -50
echo '=== H7/etc allocator_host ==='
grep -rn -B2 -A8 '"name" *: *"allocator_host"' "$E" 2>/dev/null | head -30
echo '=== H7 /dev/dri references in etc ==='
grep -rn '/dev/dri' "$E" 2>/dev/null | head -5
