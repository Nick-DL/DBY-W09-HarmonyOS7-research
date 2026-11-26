#!/bin/bash
set -u
SYS=/var/tmp/w10sys/system
V=/var/tmp/w10mnt-vendor
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/vendor-transplant/raw
mkdir -p "$OUT"

echo "=== H7 mesa/gallium files ==="
ls -la "$SYS/lib64/" | grep -Ei 'gallium|mesa|vulkan|swiftshader|dri|gbm|EGL' | head -40
echo
echo "=== libgallium freedreno/kgsl/adreno evidence ==="
G="$SYS/lib64/libgallium-25.0.1.so"
if [ -f "$G" ]; then
  ls -l "$G"
  readelf -d "$G" | grep -E 'SONAME|NEEDED'
  strings -n 5 "$G" | grep -aiE 'freedreno|fd_kgsl|kgsl|a6xx|a5xx|adreno|/dev/dri|/dev/kgsl|turnip|drm' | sort -u | head -80
else
  echo "MISSING $G"
fi
echo
echo "=== libEGL_mesa platform/window-system strings ==="
strings -n 4 "$SYS/lib64/libEGL_mesa.so" | grep -aiE 'OHOS|ohos|platform|surfaceless|gbm|native_window|NativeWindow|surface|drm|kgsl|property|persist\.sys\.graphic|mesa3d|egl' | sort -u | head -100
echo
echo "=== libEGL.so backend selection strings (impl/mesa/property) ==="
strings -n 4 "$SYS/lib64/libEGL.so" | grep -aiE 'libEGL_impl|libEGL_mesa|impl|mesa|property|persist\.sys|graphic|vendor|chipsetsdk|passthrough|dlopen|egl\.cfg|prefix' | sort -u | head -120
echo
echo "=== H7 render_service NEEDED ==="
readelf -d "$SYS/bin/render_service" | grep -E 'SONAME|NEEDED|RPATH|RUNPATH'
echo
echo "=== H7 render_service gpu/egl strings ==="
strings -n 5 "$SYS/bin/render_service" | grep -aiE 'libEGL|libGLES|libgallium|libmali|/dev/mali|mali0|kgsl|/dev/dri|vulkan|libsurface|libdisplay_buffer|liballocator|libcomposer|ohos' | sort -u | head -60
echo
echo "=== egl/mesa config files in donor ==="
find "$SYS/etc" "$V/etc" -maxdepth 4 \( -iname '*egl*' -o -iname '*mesa*' -o -iname '*graphic*' -o -iname 'ld.config*' \) 2>/dev/null | head -40
echo
echo "=== param defaults referencing graphic/mesa/egl ==="
grep -rIl -E 'mesa|libEGL|graphic\.' "$SYS/etc/param" "$V/etc/param" 2>/dev/null | head -20
grep -rIh -E 'persist\.sys\.graphic|mesa|Egl|EGL' "$SYS/etc/param" "$V/etc/param" 2>/dev/null | head -60
