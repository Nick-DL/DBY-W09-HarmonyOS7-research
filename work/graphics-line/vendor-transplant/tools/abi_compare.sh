#!/bin/bash
set -u
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/vendor-transplant/device-pull
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/vendor-transplant/raw
mkdir -p "$OUT/dby" "$OUT/h7"
: > "$OUT/dby/abi-summary.txt"
: > "$OUT/h7/abi-summary.txt"

logf() { echo "$@" | tee -a "$OUT/dby/abi-summary.txt" >/dev/null; }

echo "=== DBY props: harmony/ohos/graphics ===" | tee "$OUT/dby/props-graphics.txt"
grep -aiE 'harmony|ohos|hmos|graphic|egl|vulkan|opengl|gpu|adreno|build.version' "$P/logs/props.txt" | head -80 | tee -a "$OUT/dby/props-graphics.txt"

echo
echo "=== vendor listing: composer/allocator/hwc/gralloc services & libs ===" | tee "$OUT/dby/vendor-listing-graphics.txt"
grep -aiE 'composer|allocator|hwcomposer|hwc|gralloc|mapper|memtrack|display' "$P/logs/vendor-lib64-ls.txt" | head -80 | tee -a "$OUT/dby/vendor-listing-graphics.txt"
echo "--- /vendor/bin listing (from props? separate) ---"

echo
echo "=== DBY pulled libs: SONAME/NEEDED/INTERP + bionic markers ===" | tee -a "$OUT/dby/abi-summary.txt"
for f in "$P"/vendor-egl/egl/*.so "$P"/vendor-lib64-graphics/*.so "$P"/vendor-hw-graphics/*.so "$P"/system-lib64/libEGL.so "$P"/system-lib64/libGLESv2.so "$P"/system-lib64/libvulkan.so "$P"/system-lib64/libc.so "$P"/system-lib64/liblog.so "$P"/system-lib64/libcutils.so "$P"/system-lib64/libgui.so "$P"/system/bin/linker64; do
  [ -f "$f" ] || continue
  echo "#### $(basename "$f")" | tee -a "$OUT/dby/abi-summary.txt"
  ls -l "$f" | awk '{print "  size:",$5}' | tee -a "$OUT/dby/abi-summary.txt"
  readelf -d "$f" 2>/dev/null | grep -E 'SONAME|NEEDED' | sed 's/^/  /' | tee -a "$OUT/dby/abi-summary.txt"
  # bionic markers
  if readelf -x .note.android.ident "$f" >/dev/null 2>&1; then echo "  note.android.ident: YES (Android/bionic build)" | tee -a "$OUT/dby/abi-summary.txt"; fi
  if strings -n 6 "$f" 2>/dev/null | grep -qaiE 'android|bionic'; then echo "  android/bionic strings: YES" | tee -a "$OUT/dby/abi-summary.txt"; fi
  echo | tee -a "$OUT/dby/abi-summary.txt"
done

echo "=== DBY bionic libc evidence (symbols only in bionic) ===" | tee -a "$OUT/dby/abi-summary.txt"
for sym in __libc_init __errno __set_errno __system_property_get __cxa_thread_atexit_impl; do
  c=$(nm -D --defined-only "$P/system-lib64/libc.so" 2>/dev/null | awk '{print $3}' | grep -c "^$sym\$" || true)
  echo "bionic libc defines ${sym}: $c" | tee -a "$OUT/dby/abi-summary.txt"
done
echo "DBY libGLESv2_adreno undefined bionic/liblog refs:" | tee -a "$OUT/dby/abi-summary.txt"
nm -D --undefined-only "$P/vendor-egl/egl/libGLESv2_adreno.so" 2>/dev/null | awk '{print $2}' | c++filt | grep -aE '^__android|^__system_property|^__errno|^liblog|^__cxa|^pthread' | head -20 | tee -a "$OUT/dby/abi-summary.txt"

# ---------------------------------------------------------------------------
SYS=/var/tmp/w10sys/system
V=/var/tmp/w10mnt-vendor
echo
echo "=== H7 vendor chipsetsdk EGL/GLES impl ABI ===" | tee -a "$OUT/h7/abi-summary.txt"
for f in "$V/lib64/chipsetsdk/libEGL_impl.so" "$V/lib64/chipsetsdk/libGLESv3_impl.so" "$V/lib64/passthrough/libEGL_impl.so" "$V/lib64/passthrough/libGLESv2_impl.so"; do
  [ -f "$f" ] || continue
  echo "#### $(basename "$f")" | tee -a "$OUT/h7/abi-summary.txt"
  readelf -d "$f" | grep -E 'SONAME|NEEDED' | sed 's/^/  /' | tee -a "$OUT/h7/abi-summary.txt"
  strings -n 5 "$f" | grep -aiE 'mali|kgsl|/dev/|gpu|egl|gles|gralloc' | sort -u | head -20 | sed 's/^/  str: /' | tee -a "$OUT/h7/abi-summary.txt"
  echo | tee -a "$OUT/h7/abi-summary.txt"
done

echo "=== H7 mali libs anywhere in donor ===" | tee -a "$OUT/h7/abi-summary.txt"
find "$V" "$SYS" /var/tmp/w10mnt-chip_prod /var/tmp/w10mnt-sys_prod -name '*mali*' 2>/dev/null | head -20 | tee -a "$OUT/h7/abi-summary.txt"

echo
echo "=== H7 librender_service_base NEEDED + EGL refs ===" | tee -a "$OUT/h7/abi-summary.txt"
readelf -d "$SYS/lib64/librender_service_base.z.so" | grep NEEDED | sed 's/^/  /' | tee -a "$OUT/h7/abi-summary.txt"
strings -n 5 "$SYS/lib64/librender_service_base.z.so" | grep -aiE 'libEGL|libGLES|libgallium|mali|kgsl|/dev/dri|/dev/mali|eglGetDisplay|eglCreate|vulkan' | sort -u | head -40 | tee -a "$OUT/h7/abi-summary.txt"

echo
echo "=== H7 libEGL.so Mesa/vendor selection strings ===" | tee -a "$OUT/h7/abi-summary.txt"
strings -n 5 "$SYS/lib64/libEGL.so" | grep -aiE 'LoadVendorDriver|LoadEgl_mesa|libEGL_impl|libEGL_mesa|persist\.sys\.graphic|const\.graphic|mesa|Mesa|property|getprop|vendor' | sort -u | head -80 | tee -a "$OUT/h7/abi-summary.txt"

echo
echo "=== H7 gallium driver evidence (llvmpipe/swrast/zink/freedreno/kgsl/panfrost) ===" | tee -a "$OUT/h7/abi-summary.txt"
strings -n 5 "$SYS/lib64/libgallium-25.0.1.so" | grep -aiE 'llvmpipe|swrast|softpipe|zink|freedreno|fd_kgsl|kgsl|panfrost|adreno|/dev/kgsl|/dev/dri|libvulkan|dri\.so|kms_swrast|virgl' | sort -u | head -80 | tee -a "$OUT/h7/abi-summary.txt"

echo
echo "=== H7 params: graphic/mesa/egl defaults ===" | tee -a "$OUT/h7/abi-summary.txt"
grep -rIh -E 'persist\.sys\.graphic|mesa|Mesa|libEGL|gl_to_vk|graphic\.' "$SYS/etc/param" "$V/etc/param" 2>/dev/null | head -80 | tee -a "$OUT/h7/abi-summary.txt"

echo
echo "=== H7 egl/mesa config files ===" | tee -a "$OUT/h7/abi-summary.txt"
find "$SYS/etc" "$V/etc" -maxdepth 4 \( -iname '*egl*' -o -iname '*mesa*' -o -iname '*graphic*' -o -iname 'ld.config*' \) 2>/dev/null | head -30 | tee -a "$OUT/h7/abi-summary.txt"
