#!/bin/bash
# probe_driver_stack.sh — R2 第 2/3 项取证：EGL/GLES/Vulkan 驱动栈 + 软件实现扫描
set -u
S=/var/tmp/w10sys/system
V=/var/tmp/w10mnt-vendor
C=/var/tmp/w10mnt-chip_prod
P=/var/tmp/w10mnt-sys_prod
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/render-probe2
EX=$OUT/evidence
mkdir -p "$EX"

echo "=== 1) driver/impl library files present ===" | tee "$EX/driver-libs-files.txt"
{
for d in "$S/lib64" "$S/lib64/chipset-sdk" "$S/lib64/chipset-sdk-sp" "$S/lib64/platformsdk" "$V/lib64" "$C/lib64" "$P/lib64"; do
  [ -d "$d" ] || continue
  echo "-- $d"
  ls "$d" 2>/dev/null | grep -iE 'egl|gles|vulkan|hvgr|gpu|gralloc|drm|display|composer|mali|kgsl|hdf|vdi|driver' | head -60
done
} >> "$EX/driver-libs-files.txt"

echo
echo "=== 2) key libs: NEEDED / init_array / strings ===" | tee "$EX/driver-libs-detail.txt"
KEYLIBS=""
for name in libEGL.so libGLESv3.so libvulkan.so libEGL_impl.so libGLESv3_impl.so \
            librender_service.z.so librender_service_base.z.so libcomposer.z.so \
            libdisplay_composer_hdi_impl_1.5.z.so libEGL_mesa.so; do
  f=$(find "$S" "$V" "$C" "$P" -name "$name" 2>/dev/null | head -1)
  [ -n "$f" ] && KEYLIBS="$KEYLIBS $f"
done
for f in $KEYLIBS; do
  {
    echo "##### $f"
    ls -la "$f"
    readelf -dW "$f" 2>/dev/null | grep -E 'NEEDED|INIT_ARRAYSZ|SONAME|RPATH|RUNPATH' | head -40
    echo "-- /dev and driver strings --"
    strings -a -n 5 "$f" | grep -iE '/dev/|hvgr|mali|kgsl|dma_heap|/dri|drm|gralloc|ioctl|LoadVendorDriver|libEGL_impl|libGLES|vulkan|ICD|icd\.' | head -80
  } >> "$EX/driver-libs-detail.txt"
  echo >> "$EX/driver-libs-detail.txt"
done

echo
echo "=== 3) strings around LoadVendorDriver in libEGL.so (ordered strings dump) ===" | tee "$EX/egl-strings.txt"
f=$(find "$S" -name libEGL.so | head -1)
strings -a -t x -n 4 "$f" | sed -n '1,400p' >> "$EX/egl-strings.txt"
echo "-- context grep --" >> "$EX/egl-strings.txt"
strings -a -t x -n 4 "$f" | grep -iE 'EGL_impl|LoadVendor|vendor|driver|config|default|/vendor|/system' | head -80 >> "$EX/egl-strings.txt"

echo
echo "=== 4) who references libEGL_impl / LoadVendorDriver / libhvgr (all libs under system,vendor,chip_prod,sys_prod) ===" | tee "$EX/driver-refs.txt"
for d in "$S" "$V" "$C" "$P"; do
  grep -rla --include='*.so' -E 'libEGL_impl|LoadVendorDriver|libhvgr' "$d" 2>/dev/null | head -40
done >> "$EX/driver-refs.txt"

echo
echo "=== 5) software Vulkan / Mesa / swiftshader / lavapipe / llvmpipe / swrast scan ===" | tee "$EX/software-vulkan-scan.txt"
{
  echo "-- candidate files (by name) --"
  for d in "$S" "$V" "$C" "$P"; do
    find "$d" -type f 2>/dev/null | grep -iE 'swiftshader|lavapipe|llvmpipe|swrast|zink|vulkan|mesa|gallium|icd|vk_' | head -80
  done
  echo
  echo "-- /system/etc/vulkan, /vendor/etc/vulkan, icd.d, hw dirs --"
  find "$S" "$V" "$C" "$P" -type d \( -name vulkan -o -name icd.d -o -name dri -o -name hw \) 2>/dev/null | head -40
  for d in "$S/etc/vulkan" "$V/etc/vulkan" "$S/lib64/hw" "$V/lib64/hw" "$C/lib64/hw"; do
    [ -e "$d" ] && { echo "== $d"; ls -la "$d" 2>/dev/null | head -40; }
  done
  echo
  echo "-- libvulkan.so strings: ICD / driver paths / swiftshader / lavapipe / zink --"
  f=$(find "$S" -name libvulkan.so | head -1)
  [ -n "$f" ] && strings -a -t x -n 4 "$f" | grep -iE 'icd|swiftshader|lavapipe|llvmpipe|zink|mesa|driver|/vendor|/system|\.json' | head -60
  echo
  echo "-- libEGL_mesa.so strings + NEEDED --"
  f=$(find "$S" -name 'libEGL_mesa.so' | head -1)
  if [ -n "$f" ]; then
    readelf -dW "$f" | grep -E 'NEEDED|SONAME' | head -20
    strings -a -n 5 "$f" | grep -iE 'swrast|llvmpipe|zink|gallium|driver|dri|mesa|/dev/dri' | head -40
  fi
  echo
  echo "-- any lib containing swrast/llvmpipe/zink/lavapipe/swiftshader strings --"
  for d in "$S" "$V" "$C" "$P"; do
    grep -rla -E 'swrast|llvmpipe|lavapipe|libvk_swiftshader|swiftshader' "$d" --include='*.so' 2>/dev/null | head -30
  done
  echo
  echo "-- mesa gallium / dri driver libs --"
  for d in "$S" "$V" "$C" "$P"; do
    find "$d" -name '*gallium*' -o -name '*dri*.so' -o -name 'libEGL_*.so' -o -name 'libGLESv*_*.so' 2>/dev/null | head -30
  done
} >> "$EX/software-vulkan-scan.txt"

echo
echo "done. evidence dir: $EX"
ls -la "$EX"
