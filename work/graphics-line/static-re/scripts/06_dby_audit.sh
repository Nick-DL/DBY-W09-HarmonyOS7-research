#!/bin/bash
# task-20: DBY 4.19 kernel panic-prone path audit for H7 graphics-reachable drivers.
set -u
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
EV=$P/work/graphics-line/static-re/evidence
SRC=/var/tmp/matepad11-kernel4-reference
{
echo '=== 1) BUG_ON / BUG() / panic() in graphics-reachable drivers (counts + samples) ==='
FILES="
$SRC/techpack/display/msm/msm_drv.c
$SRC/techpack/display/msm/msm_gem.c
$SRC/techpack/display/msm/msm_gem_prime.c
$SRC/techpack/display/msm/msm_fbdev.c
$SRC/techpack/display/msm/sde_crtc.c
$SRC/techpack/display/msm/sde_plane.c
$SRC/techpack/display/msm/sde_connector.c
$SRC/techpack/display/msm/msm_atomic.c
$SRC/techpack/display/msm/sde_dbg.c
$SRC/drivers/gpu/msm/kgsl.c
$SRC/drivers/gpu/msm/kgsl_mmu.c
$SRC/drivers/gpu/msm/kgsl_sharedmem.c
$SRC/drivers/gpu/msm/kgsl_drawobj.c
$SRC/drivers/staging/android/ion/ion.c
$SRC/drivers/staging/android/ion/ion-ioctl.c
$SRC/drivers/staging/android/ion/ion_heap.c
$SRC/drivers/staging/android/ion/msm/msm_ion.c
$SRC/drivers/dma-buf/dma-buf.c
$SRC/drivers/dma-buf/sync_file.c
$SRC/drivers/dma-buf/dma-fence.c
$SRC/drivers/char/adsprpc.c
$SRC/drivers/gpu/drm/drm_ioctl.c
$SRC/drivers/video/fbdev/core/fbmem.c
"
for f in $FILES; do
  [ -f "$f" ] || { echo "MISSING $f"; continue; }
  n=$(grep -cE 'BUG_ON|BUG\(\)|panic\(' "$f" 2>/dev/null || true)
  echo "--- $(echo "$f" | sed "s#$SRC/##")  BUG_ON/BUG/panic count=$n"
  [ "$n" != "0" ] && grep -nE 'BUG_ON|BUG\(\)|panic\(' "$f" | head -12
done
echo
echo '=== 2) ioctl dispatch entry points in those drivers ==='
for f in "$SRC/techpack/display/msm/msm_drv.c" "$SRC/techpack/display/msm/msm_gem.c" \
         "$SRC/drivers/gpu/msm/kgsl.c" "$SRC/drivers/staging/android/ion/ion-ioctl.c" \
         "$SRC/drivers/dma-buf/sync_file.c" "$SRC/drivers/char/adsprpc.c"; do
  [ -f "$f" ] || continue
  echo "--- $(echo "$f" | sed "s#$SRC/##")"
  grep -nE '\.unlocked_ioctl|\.compat_ioctl|static long .*ioctl|_ioctl\(' "$f" | head -12
done
echo
echo '=== 3) msm_drm ioctl table (custom MSM ioctls) ==='
grep -nE 'DRM_IOCTL_DEF|msm_ioctl' "$SRC/techpack/display/msm/msm_drv.c" 2>/dev/null | head -20
echo
echo '=== 4) DRM atomic commit validation order (does non-master reach driver checks?) ==='
grep -nE 'drm_atomic_nonblocking_commit|drm_atomic_commit|drm_mode_atomic_ioctl|DRM_MASTER|drm_ioctl_permit' "$SRC/drivers/gpu/drm/drm_atomic_uapi.c" "$SRC/drivers/gpu/drm/drm_ioctl.c" 2>/dev/null | head -20
echo
echo '=== 5) KGSL ioctl: unknown ioctl handling + BUG_ON reachable? ==='
grep -nE 'default:|BUG_ON|EINVAL|kgsl_ioctl\(' "$SRC/drivers/gpu/msm/kgsl.c" 2>/dev/null | sed -n '1,40p'
echo
echo '=== 6) ion custom ioctls (Huawei extras) ==='
grep -nE 'ION_IOC_CUSTOM|ion_ioctl_|case ION_IOC|BUG_ON|copy_from_user|EINVAL' \
  "$SRC/drivers/staging/android/ion/ion-ioctl.c" "$SRC/drivers/staging/android/ion/msm/msm_ion.c" 2>/dev/null | head -40
echo
echo '=== 7) fbdev ioctl handlers (H7 fb0 path) ==='
for f in "$SRC/drivers/video/fbdev/core/fbmem.c" "$SRC/drivers/video/fbdev/core/fbcmap.c"; do
  [ -f "$f" ] && { echo "--- $(basename "$f")"; grep -nE 'FBIOGET_VSCREENINFO|FBIOPUT_VSCREENINFO|FBIOBLANK|do_fb_ioctl|BUG_ON|WARN_ON' "$f" | head -15; }
done
echo
echo '=== 8) H7 render-serving libs NEEDED libion / direct ion symbols? ==='
SYS=/var/tmp/w10sys/system
VEN=/var/tmp/w10mnt-vendor
find "$SYS" "$VEN" -maxdepth 4 \( -name 'libion*.so*' -o -name '*ion.framework*' \) 2>/dev/null | head -10
for f in "$SYS/lib64/libEGL.so" "$VEN/lib64/passthrough/libmaleoon_v300.so" \
         "$VEN/lib64/libdisplay_composer_vdi_impl.z.so" "$VEN/lib64/passthrough/indirect/libdisplay_buffer_vdi_impl.z.so"; do
  [ -f "$f" ] || continue
  echo "--- $(basename "$f")"; readelf -d "$f" 2>/dev/null | grep NEEDED | sed 's/.*\[//;s/\]//' | tr '\n' ' '; echo
done
echo
echo '=== 9) fake GPU/display nodes in current harness builds? ==='
grep -rnE '/dev/(hvgr|mali|dpu|gfx|scene_ctrl|hisi_perf|dma_heap|system_heap|newhvgr)' \
  "$P/work/harness-v2" "$P/work/boot-image" "$P/work/graphics-line" --include='*.c' --include='*.h' --include='*.sh' 2>/dev/null | grep -v 'static-re/scripts' | head -30
echo
echo '=== 10) helper binaries/libhvgr in H7 ==='
find "$VEN" "$SYS" -maxdepth 4 \( -iname '*hvgr*' -o -iname 'libmaleoon*' -o -iname 'libsquid*' \) 2>/dev/null | head -20
} > "$EV/06-dby-panic-audit.txt" 2>&1
echo "wrote $EV/06-dby-panic-audit.txt"
wc -l "$EV/06-dby-panic-audit.txt"
