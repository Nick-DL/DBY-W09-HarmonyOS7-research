#!/bin/bash
set -u
SYS=/var/tmp/w10sys/system
V=/var/tmp/w10mnt-vendor
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/vendor-transplant/raw
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/vendor-transplant/device-pull
mkdir -p "$OUT/h7" "$OUT/dby"

echo "=== H7 chipsetsdk EGL/GLES impl ==="
for f in "$V/lib64/chipsetsdk/libEGL_impl.so" "$V/lib64/chipsetsdk/libGLESv3_impl.so" "$V/lib64/passthrough/libEGL_impl.so" "$V/lib64/passthrough/libGLESv2_impl.so"; do
  [ -f "$f" ] || { echo "$f MISSING"; continue; }
  echo "#### $f"
  readelf -d "$f" | grep -E 'SONAME|NEEDED' | sed 's/^/  /'
  echo "  mali/dev strings:"
  strings -n 5 "$f" | grep -aiE 'mali|kgsl|/dev/|gpu|eglGetDisplay|glGetString' | sort -u | head -15 | sed 's/^/    /'
done

echo
echo "=== H7 mali libs search ==="
find "$V" "$SYS" /var/tmp/w10mnt-chip_prod /var/tmp/w10mnt-sys_prod -iname '*mali*' 2>/dev/null | head -20

echo
echo "=== H7 librender_service_base NEEDED + egl strings ==="
readelf -d "$SYS/lib64/librender_service_base.z.so" | grep NEEDED | sed 's/^/  /'
strings -n 5 "$SYS/lib64/librender_service_base.z.so" | grep -aiE 'libEGL|libGLES|libgallium|mali|kgsl|/dev/dri|/dev/mali|eglGetDisplay|eglCreate|vulkan|libsurface' | sort -u | head -40

echo
echo "=== H7 libEGL.so backend selection ==="
strings -n 4 "$SYS/lib64/libEGL.so" | grep -aiE 'LoadVendorDriver|LoadEgl_mesa|libEGL_impl|libEGL_mesa|persist\.sys\.graphic|const\.graphic|Mesa|mesa3d|property|getprop|prefix|vendor' | sort -u | head -100

echo
echo "=== H7 gallium driver evidence ==="
strings -n 5 "$SYS/lib64/libgallium-25.0.1.so" | grep -aiE 'llvmpipe|swrast|softpipe|zink|freedreno|kgsl|panfrost|adreno|/dev/dri|/dev/kgsl|kms_swrast|virgl|dri\.so|libvulkan' | sort -u | head -100

echo
echo "=== H7 params / configs: graphic & mesa ==="
grep -rIh -E 'persist\.sys\.graphic|mesa|Mesa|libEGL|gl_to_vk|graphic\.' "$SYS/etc/param" "$V/etc/param" 2>/dev/null | head -80
find "$SYS/etc" "$V/etc" -maxdepth 4 \( -iname '*egl*' -o -iname '*mesa*' -o -iname '*graphic*' -o -iname 'ld.config*' \) 2>/dev/null | head -30

echo
echo "=== DBY bionic / system libs evidence ==="
for f in "$P/system-lib64/libc.so" "$P/system-lib64/linker64" "$P/system-lib64/libEGL.so" "$P/system-lib64/libGLESv2.so" "$P/system-lib64/libgui.so"; do
  [ -f "$f" ] || continue
  echo "#### $(basename "$f")"
  readelf -d "$f" | grep -E 'SONAME|NEEDED' | sed 's/^/  /'
  readelf -x .note.android.ident "$f" >/dev/null 2>&1 && echo "  note.android.ident: YES" || echo "  note.android.ident: no"
  strings -n 6 "$f" | grep -aiE 'android|bionic' | sort -u | head -6 | sed 's/^/  str: /'
done
echo "-- bionic libc symbols:"
for sym in __libc_init __errno __set_errno __system_property_get __cxa_thread_atexit_impl; do
  c=$(nm -D --defined-only "$P/system-lib64/libc.so" 2>/dev/null | awk '{print $3}' | grep -c "^$sym\$" || true)
  echo "  bionic libc defines $sym: $c"
done
echo "-- libGLESv2_adreno undefined bionic refs:"
nm -D --undefined-only "$P/vendor-egl/egl/libGLESv2_adreno.so" 2>/dev/null | awk '{print $2}' | c++filt | grep -aE '^__android|^__system_property|^__errno|^_ZN7android|^liblog' | head -20
