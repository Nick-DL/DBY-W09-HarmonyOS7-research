#!/bin/bash
# G4 survey 4: gallium swrast symbol evidence, vulkan ICDs, bootpic/media assets,
# EGL wrapper mesa switch hints, DBY vendor graphics stack listing, static-re reset clues.
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/software-fallback/data/h7-graphics-survey4.txt
exec > "$OUT" 2>&1
SYS=/var/tmp/w10sys
VEN=/var/tmp/w10mnt-vendor
PROD=/var/tmp/w10mnt-sys_prod
CHIP=/var/tmp/w10mnt-chip_prod
PROJ=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
G=$PROJ/work/graphics-line

echo "############ A. libgallium: swrast/llvmpipe/lavapipe evidence ############"
f="$SYS/system/lib64/libgallium-25.0.1.so"
echo "-- exact strings --"
for pat in 'llvmpipe' 'lavapipe' 'swrast' 'softpipe' 'kms_swrast' 'zink' 'LLVM' 'lp_build' 'draw_' 'sw_screen' 'vgem'; do
  c=$(strings -a "$f" | grep -c -- "$pat" 2>/dev/null || true)
  echo "  $pat : $c"
done
echo "-- dynamic symbols of interest --"
readelf --dyn-syms -W "$f" 2>/dev/null | grep -iE 'swrast|llvmpipe|lavapipe|softpipe|zink|dri' | head -40
echo "-- strings around swrast --"
strings -a "$f" | grep -iE 'swrast|llvmpipe|lavapipe|softpipe' | sort -u | head -80
echo

echo "############ B. Vulkan stack in donor ############"
find "$SYS" "$VEN" "$PROD" "$CHIP" -maxdepth 6 \( -iname '*vulkan*' -o -iname 'libvk*' -o -iname '*vk_*' \) 2>/dev/null | head -60
echo "-- /vendor/etc/vulkan --"
find "$VEN" -path '*vulkan*' -maxdepth 6 2>/dev/null | head -40
for f2 in "$VEN/etc/vulkan/icd.d"/*.json "$SYS/system/etc/vulkan/icd.d"/*.json; do
  [ -f "$f2" ] || continue
  echo "--- $f2 ---"; cat "$f2"
done
echo "-- H7 libvulkan.so --"
for v in "$SYS/system/lib64/libvulkan.so" "$VEN/lib64/libvulkan.so" "$VEN/lib64/libvulkan_huawei.so"; do
  [ -f "$v" ] || continue
  echo "=== $v ($(stat -c%s "$v") B) ==="
  file "$v"
  readelf -d "$v" 2>/dev/null | grep -E 'NEEDED|SONAME'
  strings -a "$v" | grep -iE 'icd|swiftshader|lavapipe|llvmpipe|hvgr|maleoon|adreno|/vendor/|/system/' | sort -u | head -40
done
echo

echo "############ C. bootpic / boot media assets ############"
echo "-- sys_prod/etc/bootanimation --"
ls -la "$PROD/etc/bootanimation" 2>/dev/null
find "$PROD/etc/bootanimation" -maxdepth 1 -type f 2>/dev/null | while read -r x; do echo "  $(basename "$x") $(stat -c%s "$x") B"; file "$x" | sed 's/^/    /'; done
echo "-- particle/transition/media in system/etc --"
for z in "$SYS/system/etc/particle01.zip" "$SYS/system/etc/particle02.zip" "$SYS/system/etc/transitionpic.zip"; do
  [ -f "$z" ] || continue
  echo "=== $(basename "$z") ($(stat -c%s "$z") B) ==="
  file "$z"
  xxd -l 64 "$z"
  unzip -l "$z" 2>/dev/null | head -20
done
echo "-- .sut files & their magic --"
find "$SYS" "$PROD" -iname '*.sut' 2>/dev/null | head -10 | while read -r x; do
  echo "=== $(basename "$x") ($(stat -c%s "$x") B) ==="; xxd -l 48 "$x"
done
echo "-- PNG/JPG/WebP assets in donor (boot/logo/start/harmony names) --"
find "$SYS" "$VEN" "$PROD" "$CHIP" -maxdepth 6 -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \) 2>/dev/null | grep -iE 'boot|logo|start|harmony|huawei|splash|welcome|scene' | head -40
echo "-- any file named *bootpic* / *bootlogo* --"
find "$SYS" "$VEN" "$PROD" "$CHIP" -iname '*bootpic*' -o -iname '*bootlogo*' -o -iname '*logo*.png' 2>/dev/null | head -30
echo

echo "############ D. H7 EGL wrapper mesa-switch hints ############"
fe="$SYS/system/lib64/libEGL.so"
echo "-- strings around mesa/GL4/useMesa --"
strings -a "$fe" | grep -iE 'mesa|GL4|gl4|useMesa|zink|vulkan|gWrapper|HookLayer|system layer|systemLayer|SystemLayer|json|GetCfgFile|bundle|Bundle' | sort -u | head -180
echo
echo "-- param keys / config keys found in libEGL --"
strings -a "$fe" | grep -E '^(persist|debug|const|ro|sys)\.' | sort -u | head -60
echo
echo "-- compare with H7 header strings: system layer manager config example path --"
strings -a "$fe" | grep -E '\.json|/system/|/vendor/|/data/|/etc/' | sort -u | head -120
echo

echo "############ E. H7 render_service GPU api selection param keys ############"
for f2 in "$SYS/system/lib64/librender_service.z.so" "$SYS/system/lib64/librender_service_base.z.so" "$SYS/system/lib64/lib2d_graphics.z.so"; do
  [ -f "$f2" ] || continue
  echo "=== $(basename "$f2") ==="
  strings -a "$f2" | grep -iE 'gl_to_vk|gltovk|gpuapi|gpu_api|GpuApi|apiType|API_TYPE|GetGpuApiType|IsUseVulkan|UseVulkan|OPENGL|VULKAN|zink|mesa' | sort -u | head -100
done
echo

echo "############ F. H7 graphics globals/params around gl_to_vk_support ############"
grep -rn 'gl_to_vk' "$SYS/system/etc" "$VEN/etc" "$PROD/etc" 2>/dev/null | head -20
echo

echo "############ G. DBY vendor graphics stack listing (other agent's pulled evidence) ############"
for f2 in "$G/vendor-transplant/raw/dby/vendor-listing-graphics.txt" "$G/vendor-transplant/raw/dby/props-graphics.txt"; do
  echo "=== $(basename "$f2") ==="
  cat "$f2" 2>/dev/null | head -120
done
echo

echo "############ H. static-re reset clues (other agent's evidence) ############"
for f2 in "$G/static-re/evidence/01-nodes-tokens.txt" "$G/static-re/evidence/02-recon.txt"; do
  echo "=== $(basename "$f2") (head) ==="
  head -80 "$f2" 2>/dev/null
done
echo

echo "############ DONE4 ############"
