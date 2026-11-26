#!/bin/bash
set -u
SYS=/var/tmp/w10sys/system
V=/var/tmp/w10mnt-vendor
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/vendor-transplant/device-pull
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/vendor-transplant/raw
mkdir -p "$OUT"

{
echo "=== A. H7 gallium driver list ==="
strings -n 4 "$SYS/lib64/libgallium-25.0.1.so" | grep -aiE 'llvmpipe|swrast|softpipe|zink|freedreno|kgsl|panfrost|maleoon|hvgr|vulkan|libgallium_dri|dri\.so|kms_swrast|virgl|libvulkan' | sort -u | head -120
echo
echo "=== B. H7 libhvgr (vendor EGL/GLES impl) device nodes / GPU nodes ==="
for f in "$V/lib64/chipsetsdk/libEGL_impl.so" "$V/lib64/passthrough/libGLESv2_impl.so"; do
  [ -f "$f" ] || continue
  echo "#### $f"
  strings -n 5 "$f" | grep -aE '/dev/|mali|hvgr|kgsl|dri|renderD|card[0-9]|gpu' | sort -u | head -40
done
echo
echo "=== C. H7 vulkan ICD configs ==="
find "$V/etc/vulkan" "$SYS/etc/vulkan" -type f 2>/dev/null | head -10
for f in $(find "$V/etc/vulkan" "$SYS/etc/vulkan" -name '*.json' 2>/dev/null | head -5); do echo "--- $f"; cat "$f"; echo; done
echo
echo "=== D. H7 libvulkan.so NEEDED + icd strings ==="
readelf -d "$SYS/lib64/libvulkan.so" | grep -E 'NEEDED|SONAME'
strings -n 5 "$SYS/lib64/libvulkan.so" | grep -aiE 'icd|json|vulkan_driver|swiftshader|lavapipe|/vendor|/system' | sort -u | head -40
echo
echo "=== E. DBY system libEGL/libGLESv2 (Android framework) ==="
for f in "$P/system-lib64/libEGL.so" "$P/system-lib64/libGLESv2.so" "$P/system-lib64/libvulkan.so"; do
  [ -f "$f" ] || continue
  echo "#### $(basename "$f")"
  readelf -h "$f" | grep -E 'Class|Machine|Type'
  readelf -d "$f" | grep -E 'SONAME|NEEDED'
  nm -D --defined-only "$f" 2>/dev/null | awk '{print $3}' | grep -E '^(egl|gl)' | head -8
  for s in eglGetDisplay glGetString eglCreateWindowSurface; do
    nm -D --defined-only "$f" 2>/dev/null | awk '{print $3}' | grep -qx "$s" && echo "  exports $s: YES" || echo "  exports $s: no"
  done
done
echo
echo "=== F. DBY vendor libEGL_adreno exports (Android EGL entry points) ==="
nm -D --defined-only "$P/vendor-egl/egl/libEGL_adreno.so" 2>/dev/null | awk '{print $3}' | grep -E '^egl' | head -20
echo "--- libGLESv2_adreno: glGetString/eglGetProcAddress"
for s in glGetString eglGetProcAddress; do
  nm -D --defined-only "$P/vendor-egl/egl/libGLESv2_adreno.so" 2>/dev/null | awk '{print $3}' | grep -qx "$s" && echo "  $s: YES" || echo "  $s: no"
done
echo
echo "=== G. DBY libc/linker bionic markers ==="
readelf -h "$P/system-lib64/linker64" | grep -E 'Class|Machine|Type|Entry'
strings -n 8 "$P/system-lib64/linker64" | grep -aiE 'Android|bionic|linker' | head -8
readelf -x .note.android.ident "$P/system-lib64/libc.so" 2>/dev/null | head -8
} > "$OUT/final-evidence.txt" 2>&1

cat "$OUT/final-evidence.txt"
