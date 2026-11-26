#!/bin/bash
# task-20 step 1: H7 graphics stack hardware-access surface (nodes/tokens/NEEDED).
set -u
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
OUT=$P/work/graphics-line/static-re
SYS=/var/tmp/w10sys/system
VEN=/var/tmp/w10mnt-vendor
CHIP=/var/tmp/w10mnt-chip_prod
EV=$OUT/evidence
mkdir -p "$EV" "$OUT/asm"
LOG=$EV/01-nodes-tokens.txt
{
echo "=== 1) target libs, size + NEEDED ==="
LIBS="
$SYS/lib64/libEGL.so
$SYS/lib64/libEGL_mesa.so
$SYS/lib64/libGLESv3.so
$SYS/lib64/libcomposer.z.so
$SYS/lib64/libvsync.z.so
$SYS/lib64/librender_service.z.so
$SYS/lib64/librender_service_base.z.so
$SYS/lib64/libsurface.z.so
$SYS/lib64/chipset-sdk-sp/libsurface.z.so
$SYS/lib64/chipset-pub-sdk/libsurface.z.so
$SYS/lib64/libdrm_service.z.so
$SYS/lib64/libdrm_taihe.z.so
$SYS/lib64/chipset-sdk/libdrm.so
$SYS/lib64/libdrm_proxy_1.0.z.so
$SYS/lib64/libvulkan.so
$SYS/lib64/libvulkan_swapchain.so
$SYS/lib64/platformsdk/libdrm_framework.z.so
$SYS/lib64/platformsdk/libegl_image.z.so
$VEN/lib64/libdisplay_composer_vdi_impl.z.so
$VEN/lib64/libdisplay_composer_service_1.5.z.so
$VEN/lib64/libdisplay_composer_driver_1.0.z.so
$VEN/lib64/passthrough/libgralloc_priv.z.so
$VEN/lib64/passthrough/libEGL_impl.so
$VEN/lib64/passthrough/libGLESv3_impl.so
$VEN/lib64/chipsetsdk/libEGL_impl.so
$VEN/lib64/chipsetsdk/libGLESv3_impl.so
$VEN/lib64/libhw_display_interface.so
$VEN/lib64/libhwdisplay_driver.z.so
$VEN/lib64/libdrm_stub_1.0.z.so
$VEN/anco_spec/vendor/lib64/libgralloc_ext.so
"
for f in $LIBS; do
  [ -f "$f" ] || { echo "MISSING $f"; continue; }
  echo "--- $f ($(stat -c%s "$f") B)"
  readelf -d "$f" 2>/dev/null | grep NEEDED | sed 's/.*\[//;s/\]//' | tr '\n' ' '; echo
done
echo
echo "=== 2) /dev + kernel-interface strings per target lib ==="
for f in $LIBS; do
  [ -f "$f" ] || continue
  echo "--- $(basename "$f")"
  strings -a "$f" | grep -aE '^/dev/|/dev/dri|/dev/mali|/dev/kgsl|/dev/ion|/dev/dma_heap|/dev/dma_buf|/dev/fb|/dev/sync|/sys/class/drm|/sys/kernel/debug|kgsl|mali|dma_heap|swrast|renderD|dri/|drmGet|drmIoctl|gbm' | sort -u | head -40
done
echo
echo "=== 3) which files mention /dev/mali or mali0 (all H7 libs/bin) ==="
grep -rla --include='*.so*' '/dev/mali' "$SYS/lib64" "$VEN/lib64" "$CHIP" 2>/dev/null | head -20
grep -rla --include='*.so*' 'mali0' "$SYS/lib64" "$VEN/lib64" "$CHIP" 2>/dev/null | head -20
echo
echo "=== 4) which files mention kgsl ==="
grep -rla --include='*.so*' 'kgsl' "$SYS/lib64" "$VEN/lib64" "$CHIP" 2>/dev/null | head -20
echo
echo "=== 5) which files mention dma_heap / /dev/ion ==="
grep -rla --include='*.so*' 'dma_heap' "$SYS/lib64" "$VEN/lib64" "$CHIP" 2>/dev/null | head -20
grep -rla --include='*.so*' '/dev/ion' "$SYS/lib64" "$VEN/lib64" "$CHIP" 2>/dev/null | head -20
echo
echo "=== 6) Mesa artifacts / dri drivers in H7 ==="
find "$SYS" "$VEN" "$CHIP" -maxdepth 5 \( -iname '*swrast*' -o -iname '*dri*' -o -iname '*gallium*' -o -iname '*zink*' -o -iname '*kgsl*' -o -iname '*vulkan_*' \) 2>/dev/null | grep -vE '\.cfg$|\.json$|\.para' | head -40
echo
echo "=== 7) libEGL / GLES impl: extra strings (open/loader lines) ==="
for f in "$SYS/lib64/libEGL.so" "$SYS/lib64/libEGL_mesa.so" "$VEN/lib64/chipsetsdk/libEGL_impl.so"; do
  [ -f "$f" ] || continue
  echo "--- $(basename "$f")"
  strings -a "$f" | grep -aE '^(lib|vendor|system)/|\.so$|dlopen|Load|mali|Mali|kms|gbm|drm|kgsl|EGL_' | sort -u | head -30
done
} > "$LOG" 2>&1
echo "wrote $LOG"
wc -l "$LOG"
