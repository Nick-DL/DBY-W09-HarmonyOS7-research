#!/bin/bash
# G4 survey 3: Mesa software driver completeness, EGL loader config, bootpic assets,
# render_service GPU-API selection keys, reusable DRM self-draw code inventory.
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback/data/h7-graphics-survey3.txt
exec > "$OUT" 2>&1
SYS=/var/tmp/w10sys
VEN=/var/tmp/w10mnt-vendor
PROD=/var/tmp/w10mnt-sys_prod
CHIP=/var/tmp/w10mnt-chip_prod
PROJ=/mnt/d/MatePad11/HarmonyOS7-DBY-W09

echo "############ A. /system/etc/graphic + bootpic.zip ############"
ls -la "$SYS/system/etc/graphic" 2>/dev/null
echo
for z in "$SYS/system/etc/graphic"/*.zip; do
  [ -f "$z" ] || continue
  echo "--- $(basename $z) ($(stat -c%s "$z") B) ---"
  unzip -l "$z" 2>/dev/null | head -40
done
echo
echo "--- bootanimation_custom_config.json (sys_prod) ---"
cat "$PROD/etc/bootanimation/bootanimation_custom_config.json" 2>/dev/null | head -60
echo
echo "--- bootanimation.para ---"
cat "$SYS/system/etc/param/bootanimation.para" 2>/dev/null
echo

echo "############ B. Mesa software driver completeness ############"
f="$SYS/system/lib64/libgallium-25.0.1.so"
ls -la "$f" 2>/dev/null
readelf -d "$f" 2>/dev/null | grep -E 'NEEDED|SONAME'
echo "--- llvmpipe/swrast/softpipe/zink/kms strings ---"
strings -a "$f" 2>/dev/null | grep -iE 'llvmpipe|softpipe|swrast|kms_swrast|zink|virgl|tegra|freedreno|panfrost|etnaviv|lima|v3d|dri\.so|_dri|LIBGL_ALWAYS_SOFTWARE|GALLIUM_DRIVER|drisw|surfaceless|DRM' | sort -u | head -120
echo
echo "--- *_dri.so / gallium target dirs anywhere ---"
find "$SYS" "$VEN" "$PROD" "$CHIP" -type f -name '*_dri.so' 2>/dev/null | head -30
find "$SYS" "$VEN" -type d -name 'gallium' 2>/dev/null | head -10
find "$SYS" "$VEN" -type d -name 'dri' 2>/dev/null | head -10
echo
echo "--- libgallium exports containing llvmpipe/swrast/drm ---"
readelf --dyn-syms -W "$f" 2>/dev/null | grep -iE 'llvmpipe|swrast|kms|drm|gallium|pipe_loader' | head -30
echo

echo "############ C. libEGL.so config/loader details ############"
fe="$SYS/system/lib64/libEGL.so"
strings -a "$fe" | grep -E '(\.[a-z]+\.json|/etc/|etc/|graphic|driver|Driver|egl_|mesa|Mesa|compatible|Compatible|config|Config|bundle|Bundle|module|Module)' | sort -u | head -160
echo
echo "--- search donor /system/etc + /vendor/etc + sys_prod for egl/graphics json cfg ---"
grep -rl -i 'libEGL\|egl_mesa\|eglWrapper' "$SYS/system/etc" "$VEN/etc" "$PROD/etc" "$CHIP/etc" 2>/dev/null | head -20
find "$SYS/system/etc" "$VEN/etc" "$PROD/etc" "$CHIP/etc" -type f \( -iname '*egl*' -o -iname '*graphic*.json' -o -iname '*gpu*.json' \) 2>/dev/null | head -30
echo
echo "--- any json with gpu/egl driver mapping ---"
grep -rl -i '"driver"\|"egl"\|"libEGL' "$SYS/system/etc" "$VEN/etc" "$PROD/etc" 2>/dev/null | head -20
echo

echo "############ D. render_service GPU-API selection: param keys and code hints ############"
for f in "$SYS/system/lib64/librender_service.z.so" "$SYS/system/lib64/librender_service_base.z.so"; do
  echo "=== $(basename $f) ==="
  strings -a "$f" | grep -E '^(persist|debug|const|ro|sys|hw)\.' | sort -u | head -120
  echo "--- gpu api / backend / skia / egl / vulkan hints ---"
  strings -a "$f" | grep -iE 'gpuapi|gpu_api|gpuApi|GpuApi|backend|Backend|SystemGpuApi|opengles|vulkan|gles|SkiaBackend|RenderContextGL|RenderContextVK|SetUpGrContext|GrContext|EGL|egl' | sort -u | head -120
done
echo

echo "############ E. vendor host graphics libs (H7 vendor) loader paths ############"
for f in "$VEN/lib64/libdisplay_composer_vdi_impl.z.so" "$VEN/lib64/libdisplay_buffer_vdi_impl.z.so"; do
  echo "=== $(basename $f) ==="
  ls -la "$f" 2>/dev/null
  readelf -d "$f" 2>/dev/null | grep -E 'NEEDED|SONAME'
  strings -a "$f" | grep -iE '/dev/|mali|kgsl|drm|dpu|gfx|gralloc|vdi|composer|buffer|dlopen|dtc|panel|lcd' | sort -u | head -80
done
echo
echo "--- vendor lib64/passthrough EGL/GLES impl files ---"
ls -la "$VEN/lib64/passthrough/libEGL_impl.so" "$VEN/lib64/passthrough/libGLESv2_impl.so" "$VEN/lib64/passthrough/libGLESv3_impl.so" 2>/dev/null
for f in "$VEN/lib64/passthrough/libEGL_impl.so" "$VEN/lib64/passthrough/libGLESv2_impl.so"; do
  [ -f "$f" ] || continue
  echo "=== $(basename $f) ==="
  readelf -d "$f" 2>/dev/null | grep -E 'NEEDED|SONAME'
  strings -a "$f" | grep -iE 'mali|kgsl|adreno|/dev/|dlopen|libEGL|libGLES|vendor|/vendor/' | sort -u | head -40
done
echo

echo "############ F. preinit DRM self-draw code inventory (reusable) ############"
for f in "$PROJ/work/boot-image/h7/fb_screen.h" "$PROJ/work/boot-image/h7/fb_screen_base.h" "$PROJ/work/boot-image/h7/drm2_section.h" "$PROJ/work/boot-image/h7/drm_legacy_section.h" "$PROJ/work/boot-image/h7/fb_legacy_drm.h" "$PROJ/work/boot-image/h7/font8x16.h"; do
  [ -f "$f" ] || continue
  echo "=== $(basename $f) ($(stat -c%s "$f") B) ==="
  grep -nE '^(static |void |int |i64 |long |unsigned |struct |typedef |#define [A-Z_]+ )' "$f" | head -40
done
echo
echo "--- fb_screen.h top comment ---"
head -40 "$PROJ/work/boot-image/h7/fb_screen.h"
echo
echo "--- drm2_section.h top comment ---"
head -40 "$PROJ/work/boot-image/h7/drm2_section.h"
echo

echo "############ G. graphics-vdi prototype files relevant to self-draw ############"
ls -la "$PROJ/work/graphics-vdi/prototype/build/" 2>/dev/null
echo "--- drm_backend.cpp function inventory ---"
grep -nE '^(static |int |void |bool |i64 |long |struct |namespace|// )' "$PROJ/work/graphics-vdi/prototype/src/drm_backend.cpp" 2>/dev/null | head -60
echo "--- composer_dby.cpp function inventory ---"
grep -nE '^(static |int |void |bool |i64 |long |struct |extern |namespace)' "$PROJ/work/graphics-vdi/prototype/src/composer_dby.cpp" 2>/dev/null | head -60
echo
echo "############ H. bootpic asset extraction result (first frame candidates) ############"
python3 - "$SYS/system/etc/graphic/bootpic.zip" <<'PY'
import sys, zipfile, os
p = sys.argv[1]
if not os.path.isfile(p):
    print("bootpic.zip NOT FOUND")
    sys.exit(0)
z = zipfile.ZipFile(p)
for i in z.infolist()[:40]:
    print("%-60s %8d %s" % (i.filename, i.file_size, i.compress_type))
PY
echo
echo "############ I. DBY vendor graphics inventory hints (existing workspace files) ############"
sed -n '1,220p' "$PROJ/work/userspace-audit/evidence/listings/vendor-full.txt" 2>/dev/null | grep -iE 'libEGL|libGLES|gralloc|allocator|composer|display|gpu|kgsl|adreno' | head -60
echo
echo "############ DONE3 ############"
