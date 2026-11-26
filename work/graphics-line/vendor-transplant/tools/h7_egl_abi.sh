#!/bin/bash
set -u
SYS=/var/tmp/w10sys/system
V=/var/tmp/w10mnt-vendor
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/vendor-transplant/raw
mkdir -p "$OUT"

sid() {
  local tag="$1" bin="$2"
  echo "######## $tag ($bin)"
  if [ ! -f "$bin" ]; then echo "MISSING"; return; fi
  ls -l "$bin"
  echo "--- ELF header/interp ---"
  readelf -h "$bin" 2>/dev/null | grep -E 'Class|Type|Machine|Entry'
  readelf -l "$bin" 2>/dev/null | grep -A1 'INTERP' | head -4
  echo "--- SONAME/NEEDED/RUNPATH ---"
  readelf -d "$bin" 2>/dev/null | grep -E 'SONAME|NEEDED|RUNPATH|RPATH'
  echo "--- exported defined dyn symbols (first 40, demangled) ---"
  nm -D --defined-only "$bin" 2>/dev/null | awk '{print $3}' | c++filt | head -40
  echo "--- strings: impl/mesa/mali/dri/kgsl/egl config paths ---"
  strings -n 5 "$bin" 2>/dev/null | grep -aiE 'libEGL_impl|libGLESv._impl|libGLESv[0-9]|mesa|mali|/dev/mali|/dev/kgsl|/dev/dri|chipsetsdk|passthrough|egl\.cfg|vulkan|libgralloc|libdrm|dlopen' | sort -u | head -60
  echo
}

sid "H7 system libEGL (frontend)" "$SYS/lib64/libEGL.so"
sid "H7 system libEGL_mesa" "$SYS/lib64/libEGL_mesa.so"
sid "H7 system libGLESv3" "$SYS/lib64/libGLESv3.so"
sid "H7 system ndk libGLESv2" "$SYS/lib64/ndk/libGLESv2.so"
sid "H7 system libvulkan" "$SYS/lib64/libvulkan.so"
sid "H7 vendor chipsetsdk libEGL_impl" "$V/lib64/chipsetsdk/libEGL_impl.so"
sid "H7 vendor chipsetsdk libGLESv3_impl" "$V/lib64/chipsetsdk/libGLESv3_impl.so"
sid "H7 vendor passthrough libEGL_impl" "$V/lib64/passthrough/libEGL_impl.so"
sid "H7 vendor passthrough libGLESv2_impl" "$V/lib64/passthrough/libGLESv2_impl.so"
sid "H7 render_service" "$SYS/bin/render_service"
sid "H7 librender_service_base" "$SYS/lib64/librender_service_base.z.so"

echo "=== H7 egl config / ld.config ==="
find "$SYS/etc" "$V/etc" -maxdepth 3 -iname '*egl*' -o -maxdepth 3 -iname 'ld.config*' -o -maxdepth 3 -iname '*graphic*config*' 2>/dev/null | head -30
echo
echo "=== H7 vendor mali-related files anywhere ==="
find "$V" -name '*mali*' -o -name 'libGLES*' -o -name 'libEGL*' 2>/dev/null | head -40
echo
echo "=== H7 vendor vulkan ICD configs ==="
find "$V/etc/vulkan" -type f 2>/dev/null -exec sh -c 'echo "--- $1"; cat "$1"' _ {} \; | head -80
