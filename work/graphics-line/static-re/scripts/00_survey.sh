#!/bin/bash
# task-20 survey: H7 graphics libs + DBY kernel source availability.
set -u
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/static-re
mkdir -p "$OUT"/{evidence,scripts,asm}
SYS=/var/tmp/w10sys/system
VEN=/var/tmp/w10mnt-vendor
CHIP=/var/tmp/w10mnt-chip_prod
SYSP=/var/tmp/w10mnt-sys_prod
SRC=/var/tmp/matepad11-kernel4-reference
{
echo '=== mounts/dirs ==='
for d in "$SYS" "$VEN" "$CHIP" "$SYSP" /var/tmp/w10parse "$SRC"; do
  if [ -d "$d" ]; then echo "OK $d"; else echo "MISSING $d"; fi
done
echo
echo '=== H7 graphics libs in system/lib64 ==='
ls -la "$SYS/lib64" 2>/dev/null | grep -iE 'libEGL|libGLES|libcomposer|libvsync|librender|libsurface|libdisplay|libdrm|libgralloc|libvulkan|libmali|libgfx|libhdi_|libhwdisplay|libhdi_display|libdisplay' | head -60
echo
echo '=== vendor/lib64 graphics-ish ==='
ls -la "$VEN/lib64" 2>/dev/null | grep -iE 'egl|gles|gralloc|display|drm|composer|mali|gpu|vulkan|dpu|gfx|buffer' | head -60
echo
echo '=== find deeper (maxdepth 3) ==='
find "$SYS" "$VEN" "$CHIP" "$SYSP" -maxdepth 4 \( -iname '*libEGL*' -o -iname '*libGLES*' -o -iname '*composer*' -o -iname '*libvsync*' -o -iname '*render_service*' -o -iname '*libsurface*' -o -iname '*gralloc*' -o -iname '*display_composer*' -o -iname '*libmali*' -o -iname '*libvulkan*' -o -iname '*libdrm*' \) 2>/dev/null | head -80
echo
echo '=== H7 chip_prod/sys_prod top dirs ==='
ls "$CHIP" 2>/dev/null | head; echo '---'; ls "$SYSP" 2>/dev/null | head
echo
echo '=== DBY kernel source target driver dirs ==='
for d in drivers/gpu/drm/msm drivers/gpu/msm drivers/staging/android/ion drivers/dma-buf drivers/char/adsprpc.c drivers/rpmsg techpack/display/msm; do
  echo "--- $SRC/$d"; find "$SRC/$d" -maxdepth 2 -name '*.c' 2>/dev/null | head -15
done
} > "$OUT/evidence/00-survey.txt" 2>&1
echo "wrote $OUT/evidence/00-survey.txt"
wc -l "$OUT/evidence/00-survey.txt"
