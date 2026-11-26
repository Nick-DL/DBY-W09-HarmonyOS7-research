#!/bin/bash
# task-20 recon: latest runtime evidence, preinit fake-node table, real library paths.
set -u
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
OUT=$P/work/graphics-line/static-re
EV=$OUT/evidence
SYS=/var/tmp/w10sys/system
VEN=/var/tmp/w10mnt-vendor
CHIP=/var/tmp/w10mnt-chip_prod
PRE=$P/work/boot-image/h7
{
echo '=== A) latest reports mentioning render_service / panic / graphics ==='
ls -t "$P/outputs/reports"/*.md 2>/dev/null | head -8
for f in $(ls -t "$P/outputs/reports"/*.md 2>/dev/null | head -8); do
  echo "--- $(basename "$f")"
  grep -nE 'render_service|PANIC|panic|图形|graphics|复位|syscall' "$f" 2>/dev/null | head -12
done
echo
echo '=== B) work/graphics-line existing ==='
find "$P/work/graphics-line" -maxdepth 3 -type f 2>/dev/null | head -30
echo
echo '=== C) resolve real paths of graphics impl libs ==='
for f in "$VEN/lib64/passthrough/libEGL_impl.so" "$VEN/lib64/passthrough/libGLESv3_impl.so" \
         "$VEN/lib64/chipsetsdk/libEGL_impl.so" "$VEN/lib64/chipsetsdk/libGLESv3_impl.so" \
         "$VEN/lib64/libdisplay_composer_vdi_impl.z.so" "$SYS/lib64/chipset-sdk/libdrm.so" \
         "$SYS/lib64/libEGL_mesa.so" "$SYS/lib64/libgallium-25.0.1.so"; do
  echo "--- $f"
  ls -la "$f" 2>/dev/null
  readlink -f "$f" 2>/dev/null
  t=$(readlink -f "$f" 2>/dev/null); [ -n "$t" ] && [ -f "$t" ] && stat -c 'real size=%s' "$t"
  [ -n "$t" ] && [ -f "$t" ] && readelf -d "$t" 2>/dev/null | grep NEEDED | sed 's/.*\[//;s/\]//' | tr '\n' ' ' && echo
done
echo
echo '=== D) preinit: graphics/dma node mknod table (scene_ctrl/hisi_perf_ctrl/hvgr/dpu/gfx/fb0/ion/dma_heap/dri) ==='
grep -nE 'scene_ctrl|hisi_perf_ctrl|hvgr|dpu_cmdlist|gfx_|fb0|lcd_cdm|graphics|/dev/ion|dma_heap|/dev/dri|kgsl|mali|drm' "$PRE/h7_preinit_v63.c" 2>/dev/null | head -60
echo
echo '=== E) H7 files referencing hvgr0 / scene_ctrl / hisi_perf_ctrl (who else) ==='
for tok in 'hvgr0' 'scene_ctrl' 'hisi_perf_ctrl'; do
  echo "--- $tok"
  grep -rla --include='*.so*' "$tok" "$SYS/lib64" "$VEN/lib64" "$CHIP" 2>/dev/null | head -10
done
echo
echo '=== F) vulkan / GPU driver impl libs in H7 ==='
grep -rla --include='*.so*' 'libvulkan' "$VEN/lib64" "$CHIP" 2>/dev/null | head -10
find "$VEN" "$CHIP" -maxdepth 5 -iname '*vulkan*' -type f 2>/dev/null | head -20
find "$VEN" "$CHIP" -maxdepth 5 -iname '*hvgr*' -o -maxdepth 5 -iname '*gpu*driver*' 2>/dev/null | head -20
} > "$EV/02-recon.txt" 2>&1
echo "wrote $EV/02-recon.txt"
wc -l "$EV/02-recon.txt"
