#!/bin/bash
set -u
SYS=/var/tmp/w10sys/system
V=/var/tmp/w10mnt-vendor
CHIP=/var/tmp/w10mnt-chip_prod
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/vendor-transplant/raw
mkdir -p "$OUT"

echo "=== H7 system graphics libs (EGL/GLES/composer/allocator) ==="
ls -la "$SYS/lib64/" | grep -Ei 'libEGL|libGLES|libvulkan|libgui|libui|libcomposer|liballocator|librender|libdisplay|libdrm|libnative' | head -60
echo
echo "=== H7 vendor graphics libs (mali/EGL/GLES/gralloc/display) ==="
ls -la "$V/lib64/" 2>/dev/null | grep -Ei 'mali|EGL|GLES|vulkan|gralloc|display|allocator|composer|drm|kgsl|gsl' | head -80
echo
echo "=== H7 chip_prod graphics libs ==="
ls -la "$CHIP/lib64/" 2>/dev/null | grep -Ei 'mali|EGL|GLES|vulkan|gralloc|display|allocator|composer|drm' | head -60
echo
echo "=== H7 system/lib64 egl impl candidates ==="
find "$SYS" -maxdepth 3 -name '*EGL*' -o -maxdepth 3 -name '*GLES*' -o -maxdepth 3 -name '*mali*' -o -maxdepth 3 -name '*vulkan*' 2>/dev/null | head -40
echo
echo "=== H7 vendor deep: egl / hw dirs ==="
find "$V" -maxdepth 4 \( -name '*EGL*' -o -name '*GLES*' -o -name '*mali*' -o -name '*gralloc*' -o -name '*vulkan*' \) 2>/dev/null | head -60
