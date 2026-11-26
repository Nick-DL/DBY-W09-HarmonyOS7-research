#!/bin/bash
# G4 survey 2: EGL loader/software path, render_service dependency graph, bootanimation assets.
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback/data/h7-graphics-survey2.txt
exec > "$OUT" 2>&1
SYS=/var/tmp/w10sys
VEN=/var/tmp/w10mnt-vendor
PROD=/var/tmp/w10mnt-sys_prod
CHIP=/var/tmp/w10mnt-chip_prod
G4=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback/data

echo "############ A. libEGL.so loader internals ############"
strings -a "$SYS/system/lib64/libEGL.so" | grep -iE 'egl|json|/vendor/|/system/|/data/|libGLES|mali|mesa|dlopen|driver|cfg|config|param|beget|ro\.|persist\.' | sort -u | head -200
echo
echo "--- libEGL.so exported symbols (EGL_*) ---"
readelf --dyn-syms -W "$SYS/system/lib64/libEGL.so" 2>/dev/null | grep -oE ' (egl|EGL_)[A-Za-z0-9_]+' | sort -u | head -80
echo

echo "############ B. libEGL_mesa.so internals ############"
f="$SYS/system/lib64/libEGL_mesa.so"
ls -la "$f"; file "$f"
readelf -d "$f" 2>/dev/null | grep -E 'NEEDED|SONAME'
strings -a "$f" | grep -iE 'libgallium|swrast|llvmpipe|softpipe|kms|dri|virgl|pipe_loader|MESA_|LIBGL|EGL_|/dev/dri|gbm|surfaceless|device_software|drm' | sort -u | head -120
echo

echo "############ C. Mesa / gallium / dri drivers anywhere in donor ############"
find "$SYS" "$VEN" "$PROD" "$CHIP" -maxdepth 5 -type f \( -iname '*gallium*' -o -iname '*swrast*' -o -iname '*llvmpipe*' -o -iname '*mesa*' -o -iname 'libEGL_*' -o -iname 'libGLES_*' \) 2>/dev/null | head -40
find "$SYS" "$VEN" -maxdepth 5 -type d \( -iname 'dri' -o -iname 'egl' \) 2>/dev/null | head -20
for d in "$SYS/system/lib64/dri" "$VEN/lib64/dri" "$SYS/vendor/lib64/dri"; do
  [ -d "$d" ] && { echo "--- $d ---"; ls -la "$d"; }
done
echo

echo "############ D. render_service shared libs: NEEDED + software/EGL/Skia strings ############"
for lib in librender_service.z.so librender_service_base.z.so librender_service_client.z.so librender_service_utils.z.so; do
  f="$SYS/system/lib64/$lib"
  [ -f "$f" ] || { echo "=== $lib MISSING ==="; continue; }
  echo "=== $lib ($(stat -c%s "$f") B) ==="
  readelf -d "$f" 2>/dev/null | grep NEEDED | sed 's/.*\[/  NEEDED /;s/\]//'
  strings -a "$f" | grep -iE 'libEGL|libGLES|mali|kgsl|/dev/|dri|skia|SkSurface|GrDirect|gpu|software|cpu|raster|RSSystemProperties|persist\.rosen|persist\.graphic|debug\.graphic|render_service|uni_render|dirty' | sort -u | head -120
done
echo

echo "############ E. Rosen/EGL related property keys found in binaries ############"
ALL=$(ls "$SYS/system/lib64"/*.z.so "$SYS/system/lib64"/*.so 2>/dev/null | grep -iE 'render|rosen|composer|graphic|surface|2d' | head -30)
for f in $ALL; do
  hits=$(strings -a "$f" | grep -E '^(persist|debug|const|ro)\.(rosen|graphic|render|gpu|display|egl)' | sort -u | head -40)
  [ -n "$hits" ] && { echo "=== $(basename $f) ==="; echo "$hits" | sed 's/^/  /'; }
done
echo

echo "############ F. bootanimation assets ############"
ls -la "$SYS/system/bin/bootanimation"
file "$SYS/system/bin/bootanimation"
readelf -d "$SYS/system/bin/bootanimation" 2>/dev/null | grep NEEDED
strings -a "$SYS/system/bin/bootanimation" | grep -iE '/system/|/data/|/vendor/|bootanim|particle|logo|\.zip|\.png|\.jpg|\.webp|resource|media' | sort -u | head -120
echo
for z in "$SYS/system/etc/particle01.zip" "$SYS/system/etc/particle02.zip" "$SYS/system/etc/transitionpic.zip"; do
  [ -f "$z" ] || continue
  echo "--- $(basename $z) ($(stat -c%s $z) B) ---"
  unzip -l "$z" 2>/dev/null | head -40
done
echo
echo "--- search all donor images for bootanimation resource dirs/files ---"
find "$SYS" "$VEN" "$PROD" "$CHIP" -maxdepth 6 \( -iname '*bootanim*' -o -iname 'bootanimation.zip' -o -iname 'particle*' -o -iname 'transitionpic*' -o -iname '*startup*image*' \) 2>/dev/null | head -60
echo
echo "--- /system/media & /vendor/media ---"
ls -la "$SYS/system/media" 2>/dev/null | head -30
find "$SYS/system/media" "$VEN/media" -maxdepth 3 -type f 2>/dev/null | head -40
echo

echo "############ G. H7 graphics configs (egl/composer/display json/cfg) ############"
find "$SYS/system/etc" "$VEN/etc" -maxdepth 4 -type f \( -iname '*egl*' -o -iname '*graphic*' -o -iname '*display*' -o -iname '*composer*' -o -iname '*render*' \) 2>/dev/null | head -60
for f in "$SYS/system/etc/egl.cfg" "$VEN/etc/egl.cfg" "$SYS/system/etc/graphics" "$VEN/etc/graphics"; do
  [ -e "$f" ] && { echo "--- $f ---"; ls -la "$f"; cat "$f" 2>/dev/null | head -60; }
done
echo

echo "############ H. DBY local graphics assets (workspace search) ############"
grep -rl 'libEGL_adreno\|libGLESv2_adreno\|libgralloc' /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work --include='*.md' --include='*.txt' --include='*.json' 2>/dev/null | head -20
echo "--- libs in /var/tmp (DBY vendor extraction?) ---"
find /var/tmp -maxdepth 3 -type d \( -iname '*dby*' -o -iname '*vendor*' \) 2>/dev/null | head -20
echo

echo "############ DONE2 ############"
