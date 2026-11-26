#!/bin/bash
set -u
SYS=/var/tmp/w10sys/system
V=/var/tmp/w10mnt-vendor
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/vendor-transplant/device-pull
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/vendor-transplant/raw

echo "=== H7 libGLESv3.so backend loading strings ==="
strings -n 5 "$SYS/lib64/libGLESv3.so" | grep -aiE 'Load|impl|mesa|Mesa|libGLES|vendor|dlopen|Failed' | sort -u | head -60

echo
echo "=== H7 vendor EGL/GLES impl file sets ==="
for d in "$V/lib64/chipsetsdk" "$V/lib64/passthrough"; do
  echo "-- $d"
  ls -la "$d" | grep -E 'EGL|GLES|hvgr|gralloc' || true
done

echo
echo "=== H7 libEGL.so: full short strings around loader ==="
strings -n 4 "$SYS/lib64/libEGL.so" | grep -aE 'Load|Mesa|mesa|impl|vendor|Failed|libEGL' | sort -u | head -80

echo
echo "=== DBY pulled library summary ==="
for f in $(find "$P/vendor-egl" "$P/vendor-lib64-graphics" "$P/vendor-hw-graphics" "$P/system-lib64" -name '*.so' -o -name linker64 2>/dev/null | sort); do
  b=$(basename "$f")
  sn=$(readelf -d "$f" 2>/dev/null | sed -n 's/.*SONAME.*\[\(.*\)\]/\1/p')
  ne=$(readelf -d "$f" 2>/dev/null | sed -n 's/.*NEEDED.*\[\(.*\)\]/\1/p' | tr '\n' ',' | sed 's/,$//')
  android="no"; readelf -x .note.android.ident "$f" >/dev/null 2>&1 && android="YES"
  echo "$b|SONAME=${sn:-?}|android_ident=$android|NEEDED=$ne"
done

echo
echo "=== DBY vendor listing: graphics-related files ==="
grep -aiE 'egl|gles|vulkan|gralloc|allocator|composer|mapper|memtrack|display|adreno|gsl|gpudata|qdmeta|drm' "$P/logs/vendor-lib64-ls.txt" | awk '{print $5, $9}' | head -120
