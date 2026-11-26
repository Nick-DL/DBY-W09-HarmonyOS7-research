#!/bin/bash
# probe_graphics_stack2.sh — R2 第 2/3 项深入取证：
#  A) vendor 的 EGL/GLES impl 库（libEGL_impl 等）依赖/字符串
#  B) 全镜像 hvgr/mali/kgsl 引用定位
#  C) H7 Mesa/gallium/dri 软件 GL 栈清点
#  D) Vulkan ICD（H7 自带 + 是否有 lavapipe/swiftshader）
set -u
S=/var/tmp/w10sys/system
V=/var/tmp/w10mnt-vendor
C=/var/tmp/w10mnt-chip_prod
P=/var/tmp/w10mnt-sys_prod
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/render-probe2
EX=$OUT/evidence
mkdir -p "$EX"

echo "=== A) vendor EGL/GLES impl libs ===" | tee "$EX/impl-libs.txt"
for f in "$V/lib64/chipsetsdk/libEGL_impl.so" "$V/lib64/chipsetsdk/libGLESv3_impl.so" \
         "$V/lib64/chipsetsdk/libGLESv2_impl.so" "$V/lib64/chipsetsdk/libGLESv1_impl.so" \
         "$S/lib64/libEGL.so" "$S/lib64/libGLESv3.so" "$S/lib64/libvulkan.so"; do
  [ -f "$f" ] || { echo "### MISSING $f"; continue; }
  {
    echo "##### $f"
    ls -la "$f" | awk '{print "  size="$5" mode="$1}'
    readelf -dW "$f" 2>/dev/null | grep -E 'NEEDED|INIT_ARRAYSZ|SONAME|RPATH|RUNPATH' | head -50
    echo "  -- /dev / driver / dlopen strings --"
    strings -a -n 4 "$f" | grep -iE '/dev/|hvgr|mali|kgsl|dma_heap|/dri|drm|gralloc|LoadVendorDriver|impl|vulkan|ICD|json|\.so$' | head -100
  } >> "$EX/impl-libs.txt"
  echo >> "$EX/impl-libs.txt"
done

echo "=== B) 全镜像 hvgr/mali/kgsl 字符串与文件 ===" | tee "$EX/hvgr-hits.txt"
{
  echo "-- 文件名含 hvgr/mali/kgsl --"
  find "$S" "$V" "$C" "$P" -iname '*hvgr*' -o -iname '*mali*' -o -iname '*kgsl*' 2>/dev/null | head -40
  echo
  echo "-- 二进制中含 hvgr 字符串的文件（前 40）--"
  for d in "$S" "$V" "$C" "$P"; do
    grep -rla --include='*.so' 'hvgr' "$d" 2>/dev/null | head -20
    grep -rla --include='*.json' -E 'hvgr|/dev/' "$d" 2>/dev/null | head -10
  done
  echo
  echo "-- 含 /dev/hvgr 或 hvgr 的字符串定位 --"
  for d in "$S" "$V" "$C" "$P"; do
    for f in $(grep -rla --include='*.so' 'hvgr' "$d" 2>/dev/null | head -10); do
      strings -a -t x -n 4 "$f" | grep -iE 'hvgr|mali|kgsl|/dev/' | head -20 | sed "s|^|  $(basename "$f"): |"
    done
  done
} >> "$EX/hvgr-hits.txt"

echo "=== C) Mesa/gallium 软件 GL 栈 ===" | tee "$EX/mesa-stack.txt"
{
  echo "-- libgallium / libEGL_mesa 文件 --"
  ls -la "$S/lib64/libgallium-25.0.1.so" "$S/lib64/libEGL_mesa.so" 2>/dev/null
  echo
  echo "-- gallium/dri 目录与 DRI 驱动 --"
  find "$S" -type d -path '*gallium*' 2>/dev/null | head -20
  find "$S" -path '*dri*' -name '*.so' 2>/dev/null | head -40
  ls -la "$S/lib64/gallium/targets/dri" 2>/dev/null | head -40
  echo
  echo "-- libgallium 中软件驱动 token 命中 --"
  for tok in swrast llvmpipe zink lavapipe virtio kms_swrast swrast_dri zink_dri; do
    c=$(grep -aoc "$tok" "$S/lib64/libgallium-25.0.1.so" 2>/dev/null || echo 0)
    echo "  $tok: $c"
  done
  echo
  echo "-- libgallium 中的 driver/path 相关 strings --"
  strings -a -t x -n 4 "$S/lib64/libgallium-25.0.1.so" | grep -iE 'swrast|llvmpipe|zink|lavapipe|kms_swrast|dri\.so|gallium/targets|/dev/dri|renderD|card0' | head -60
  echo
  echo "-- libEGL_mesa strings（EGL 平台/驱动选择）--"
  strings -a -t x -n 4 "$S/lib64/libEGL_mesa.so" | grep -iE 'swrast|llvmpipe|zink|gallium|dri2|/dev/dri|card0|renderD|surfaceless|device|platform' | head -60
} >> "$EX/mesa-stack.txt"

echo "=== D) Vulkan ICD 清单 ===" | tee "$EX/vulkan-icd.txt"
{
  echo "-- vendor icd.d 内容 --"
  ls -la "$V/etc/vulkan/icd.d" 2>/dev/null
  for f in "$V"/etc/vulkan/icd.d/*.json; do [ -f "$f" ] && { echo "== $f"; cat "$f"; echo; }; done
  echo "-- system implicit layers --"
  ls -la "$S/etc/vulkan/implicit_layer.d" 2>/dev/null
  for f in "$S"/etc/vulkan/implicit_layer.d/*.json; do [ -f "$f" ] && { echo "== $f"; cat "$f"; echo; }; done
  echo "-- 所有 icd.d 目录 --"
  find "$S" "$V" "$C" "$P" -type d -name icd.d 2>/dev/null
  echo
  echo "-- 全镜像含 lavapipe/lvp/swiftshader/vk_swiftshader 的文件（名称+字符串）--"
  for d in "$S" "$V" "$C" "$P"; do
    find "$d" -type f 2>/dev/null | grep -iE 'lvp|lavapipe|swiftshader|vk_swiftshader|vulkan.*driver|libvulkan_' | head -40
    grep -rla --include='*.so' -E 'lavapipe|libvk_swiftshader|swiftshader' "$d" 2>/dev/null | head -10
    grep -rla --include='*.json' -E 'lavapipe|swiftshader|ICD' "$d" 2>/dev/null | head -20
  done
} >> "$EX/vulkan-icd.txt"

echo "=== E) Vulkan 驱动库与 loader 行为 ===" | tee "$EX/vulkan-driver.txt"
{
  echo "-- vendor 中 vulkan 相关库 --"
  find "$V" "$S" -iname '*vulkan*' 2>/dev/null | head -40
  echo
  echo "-- libvulkan.so: INIT_ARRAYSZ + 关键 strings --"
  readelf -dW "$S/lib64/libvulkan.so" | grep -E 'NEEDED|INIT_ARRAYSZ|SONAME'
  strings -a -t x -n 6 "$S/lib64/libvulkan.so" | grep -iE 'icd\.d|vulkan/|driver|json|\.so$|scan' | head -60
  echo
  echo "-- 可能的 H7 GPU vulkan 驱动库（含 vk_icd/vkCreateInstance 导出）--"
  for d in "$S/lib64" "$V/lib64" "$V/lib64/chipsetsdk" "$S/lib64/chipset-sdk" "$S/lib64/chipset-sdk-sp"; do
    [ -d "$d" ] || continue
    for f in "$d"/*.so; do
      [ -f "$f" ] || continue
      if strings -a "$f" 2>/dev/null | grep -q 'vk_icdGetInstanceProcAddr\|vk_icdNegotiateLoaderICDInterfaceVersion'; then
        echo "  ICD-LIKE: $f ($(stat -c %s "$f") bytes)"
      fi
    done
  done
} >> "$EX/vulkan-driver.txt"

echo "done: $EX"
ls -la "$EX"
