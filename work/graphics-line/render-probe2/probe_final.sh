#!/bin/bash
# probe_final.sh — 补齐报告所需证据：vendor 显示/GPU 库 /dev 引用、软件渲染开关、Vulkan loader 路径、maleoon 依赖
set -u
S=/var/tmp/w10sys/system
V=/var/tmp/w10mnt-vendor
C=/var/tmp/w10mnt-chip_prod
P=/var/tmp/w10mnt-sys_prod
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/render-probe2
EX=$OUT/evidence
mkdir -p "$EX"

echo "=== 1) vendor 显示/GPU 库的 /dev 引用 ===" | tee "$EX/vendor-dev-refs.txt"
{
  for f in "$V/lib64/libdisplayengine_module.so" "$V/lib64/libdisplay_composer_vdi_impl.z.so" \
           "$V/lib64/libdisplayengine_driver.z.so" "$V/lib64/libdisplay_deg_engine.so" \
           "$V/lib64/libdisplay_hdr_engine.so" "$V/lib64/libcomposer_buffer_cache.z.so" \
           "$V/lib64/lib_hdi_fac_displayengine_interface.so" \
           "$V/lib64/chipsetsdk/libmaleoon_v300.so" "$V/lib64/passthrough/libmaleoon_v300.so"; do
    [ -f "$f" ] || continue
    echo "-- $(basename "$f") ($(stat -c %s "$f") bytes)"
    strings -a -n 5 "$f" | grep -E '/dev/[A-Za-z0-9_./-]+|/sys/devices/platform/[A-Za-z0-9_.-]+' | sort -u | head -30
  done
} >> "$EX/vendor-dev-refs.txt"

echo
echo "=== 2) render_service / librender_service 的 GPU/软件渲染开关字符串 ===" | tee "$EX/render-gpu-switch.txt"
{
  for f in "$S/bin/render_service" "$S/lib64/librender_service.z.so" "$S/lib64/librender_service_base.z.so"; do
    echo "-- $(basename "$f")"
    strings -a -n 5 "$f" | grep -iE 'gpu|software|cpu|render.*mode|isgpu|disable.*gpu|rs\.|persist\.rosen|render_service\.|skia|vulkan|opengl|egl' | head -60
  done
} >> "$EX/render-gpu-switch.txt"

echo
echo "=== 3) H7 libvulkan.loader ICD 搜索路径字符串（精确）===" | tee "$EX/libvulkan-paths.txt"
strings -a -t x -n 5 "$S/lib64/libvulkan.so" | grep -E 'icd|vulkan|/vendor|/system|\.json|VK_' | head -40 >> "$EX/libvulkan-paths.txt"

echo
echo "=== 4) libmaleoon_v300.so NEEDED / 构造器 / hvgr 依赖 ===" | tee "$EX/maleoon-deps.txt"
F=$V/lib64/passthrough/libmaleoon_v300.so
{
  ls -la "$F" 2>/dev/null
  readelf -dW "$F" 2>/dev/null | grep -E 'NEEDED|SONAME|INIT_ARRAYSZ'
  echo "-- 需要的 libhvgr/libdrm 等 --"
  strings -a -n 5 "$F" | grep -iE '\.so$|libhvgr|libdrm|libdisplay|libc\.so|libc\+\+' | head -40
  echo "-- 构造器数量（readelf section）--"
  readelf -SW "$F" 2>/dev/null | grep -E '\.init_array|\.ctors'
} >> "$EX/maleoon-deps.txt"

echo
echo "=== 5) H7 init 环境下 render 启动方式（graphic.cfg 关键字段）===" | tee "$EX/render-cfg.txt"
sed -n '/"name" : "render_service"/,/}/p' "$S/etc/init/graphic.cfg" | head -45 >> "$EX/render-cfg.txt"
echo
echo "=== 6) 是否有 glibc/Android graphics 兼容路径（libEGL_mesa 使用者 & 兼容配置）===" | tee "$EX/mesa-users.txt"
grep -rla --include='*.so' 'libEGL_mesa' "$S" "$V" 2>/dev/null | head -10 >> "$EX/mesa-users.txt"
grep -rha -E 'libEGL_mesa|zink|swrast|llvmpipe' "$S/etc" "$V/etc" 2>/dev/null | head -20 >> "$EX/mesa-users.txt"

echo done
