#!/bin/bash
# G4 software-render / self-drawn-first-frame survey (read-only donor scan).
# Output: work/graphics-line/software-fallback/data/h7-graphics-survey.txt
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback/data/h7-graphics-survey.txt
exec > "$OUT" 2>&1
SYS=/var/tmp/w10sys
VEN=/var/tmp/w10mnt-vendor
PROD=/var/tmp/w10mnt-sys_prod
CHIP=/var/tmp/w10mnt-chip_prod

echo "############ 0. environment ############"
ls -d $SYS $VEN $PROD $CHIP 2>/dev/null
echo

echo "############ 1. graphics-related libraries in H7 system/vendor ############"
for d in "$SYS/system/lib64" "$SYS/system/lib64/module" "$SYS/system/lib64/module/multimedia" "$VEN/lib64" "$VEN/lib64/egl" "$VEN/lib64/hw" "$VEN/lib64/passthrough" "$CHIP/lib64"; do
  [ -d "$d" ] || continue
  echo "--- $d ---"
  ls "$d" 2>/dev/null | grep -iE 'render|rosen|skia|2d|graphic|egl|gles|vulkan|mali|composer|surface|vsync|raster|rs_|frame|hdi|display|buffer|allocator|drm|kgsl|gpu|canvas' | head -80
done
echo

echo "############ 2. render_service binary ############"
ls -la "$SYS/system/bin/render_service" 2>/dev/null
readelf -d "$SYS/system/bin/render_service" 2>/dev/null | grep -E 'NEEDED|RPATH|RUNPATH'
echo "--- /dev & dlopen & software strings ---"
strings -a "$SYS/system/bin/render_service" 2>/dev/null | grep -iE '/dev/|\.z\.so|dlopen|egl|gles|mali|kgsl|drm|dri|skia|render_service|vdi|composer|hdf|dma|gralloc' | sort -u | head -120
echo

echo "############ 3. render/rosen core libs: inventory + NEEDED ############"
for lib in $(ls "$SYS/system/lib64" 2>/dev/null | grep -iE 'render|rosen|rs_|2d_graphics|skia|surface|composer|vsync|graphic' | head -40); do
  f="$SYS/system/lib64/$lib"
  echo "=== $lib ($(stat -c%s "$f" 2>/dev/null) B) ==="
  readelf -d "$f" 2>/dev/null | grep NEEDED | sed 's/.*\[/  NEEDED /;s/\]//'
done
echo

echo "############ 4. software/CPU rendering hints across graphics libs ############"
LIBS=$(ls "$SYS/system/lib64"/*.so "$SYS/system/lib64"/*.z.so 2>/dev/null | grep -iE 'render|rosen|graphic|skia|2d|surface|composer|egl|gles' | head -40)
for f in $LIBS; do
  n=$(basename "$f")
  hits=$(strings -a "$f" 2>/dev/null | grep -iE 'software|softpipe|swiftshader|llvmpipe|makeRaster|SkSurface::MakeRaster|kRaster|CPU|Raster|SkiaBackend|disable.*gpu|no.*gpu|fallback' | sort -u | head -30)
  if [ -n "$hits" ]; then
    echo "=== $n ==="
    echo "$hits" | sed 's/^/  /'
  fi
done
echo

echo "############ 5. param keys related to graphics ############"
grep -rn -iE 'rosen|graphic|render|skia|egl|gles|gpu|mali|display|composer|vsync|drm' \
  "$SYS/system/etc/param"/*.para "$SYS/system/etc/param"/*.para.dac 2>/dev/null | head -150
echo

echo "############ 6. libEGL / libGLES implementation shape ############"
for lib in libEGL.so libGLESv3.so libGLESv2.so libGLESv1_CM.so libvulkan.so libvulkan_1.so; do
  f="$SYS/system/lib64/$lib"
  [ -f "$f" ] || f="$VEN/lib64/$lib"
  [ -f "$f" ] || continue
  echo "=== $lib ($(stat -c%s "$f") B) ==="
  file "$f" | sed 's/^/  /'
  readelf -d "$f" 2>/dev/null | grep NEEDED | sed 's/.*\[/  NEEDED /;s/\]//'
  strings -a "$f" 2>/dev/null | grep -viE '^_Z|^__|GL_|EGL_|gl[A-Z]|egl[A-Z]' | grep -iE 'libEGL|libGLES|mali|adreno|kgsl|vendor|dlopen|/dev/|/vendor/|swiftshader|software|mesa|gallium' | sort -u | head -40
done
echo

echo "############ 7. skia/2d library presence & size ############"
find "$SYS" "$VEN" "$CHIP" -maxdepth 4 -type f \( -name '*skia*' -o -name '*2d_graphics*' -o -name '*canvas*' -o -name '*raster*' \) 2>/dev/null | head -40
echo

echo "############ 8. boot animation / logo assets ############"
ls -la "$SYS/system/media" 2>/dev/null | head -30
find "$SYS/system" -maxdepth 3 \( -iname '*bootanimation*' -o -iname '*logo*' -o -iname '*.zip' \) 2>/dev/null | head -20
ls -la "$VEN/media" 2>/dev/null | head -20
echo

echo "############ 9. bootanimation.cfg / service details ############"
cat "$SYS/system/etc/init/bootanimation.cfg" 2>/dev/null | head -80
echo

echo "############ 10. SceneBoard / launcher first-frame hints (bundle names) ############"
ls "$SYS/system/etc" | grep -iE 'scene|launcher|bootanim' | head -10
grep -rn -iE 'bootanimation|sceneboard' "$SYS/system/etc/param"/*.para 2>/dev/null | head -20
echo

echo "############ DONE ############"
