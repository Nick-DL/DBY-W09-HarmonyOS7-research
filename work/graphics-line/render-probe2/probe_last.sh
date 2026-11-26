#!/bin/bash
# probe_last.sh — 最后一批证据：render CPU/GPU 模式开关、Vulkan ICD 环境变量、DBY 内核能力
set -u
S=/var/tmp/w10sys/system
V=/var/tmp/w10mnt-vendor
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/render-probe2
EX=$OUT/evidence
mkdir -p "$EX"
K=/var/tmp/matepad11-kernel4-reference

echo "=== 1) render_service CPU/GPU 渲染模式开关 / renderModeConfig ===" | tee "$EX/render-mode-keys.txt"
{
  for f in "$S/lib64/librender_service.z.so" "$S/lib64/librender_service_base.z.so" "$S/bin/render_service"; do
    echo "-- $(basename "$f")"
    strings -a -n 5 "$f" | grep -iE 'renderMode|render_mode|persist\.|param|gpu type|drawing|software|cpu|offline|disable' | head -80
  done
} >> "$EX/render-mode-keys.txt"

echo
echo "=== 2) H7 libvulkan loader 环境变量支持（VK_ICD_FILENAMES / VK_LAYER_PATH / icd.d）===" | tee "$EX/vulkan-env.txt"
{
  strings -a -n 5 "$S/lib64/libvulkan.so" | grep -E 'VK_ICD|VK_LAYER|VK_DRIVER|icd\.d|vulkan/icd|VK_LOADER|loader_settings' | head -20
} >> "$EX/vulkan-env.txt"

echo
echo "=== 3) DBY 4.19 kernel 配置能力（panic/tracing/dma-heap/ion/kgsl）===" | tee "$EX/dby-kernel-config.txt"
{
  if [ -f "$K/.config" ]; then
    grep -E 'CONFIG_(KPROBE_EVENTS|FTRACE|FUNCTION_TRACER|DYNAMIC_FTRACE|PANIC_ON_OOPS|DMABUF_HEAPS|ION|KGSL|DRM_MSM|FB|PSERIES|PSTORE|STACKTRACE|KALLSYMS|DEBUG_KERNEL|FTRACE_SYSCALLS)=' "$K/.config" | head -40
  else
    echo "(no $K/.config)"
    ls "$K" 2>/dev/null | head -20
  fi
} >> "$EX/dby-kernel-config.txt"

echo
echo "=== 4) libmaleoon/libhvgr 构造器数量 & 依赖 gralloc/dma_heap 细节 ===" | tee "$EX/hvgr-details.txt"
{
  F=$V/lib64/passthrough/libmaleoon_v300.so
  readelf -SW "$F" | grep -E 'init_array|ctors'
  echo "-- 构造器数量 = INIT_ARRAYSZ/8 --"
  readelf -dW "$F" | grep INIT_ARRAYSZ
  echo "-- gralloc/dma_heap 相关真实库 --"
  find "$S" "$V" -maxdepth 3 \( -name 'libdmabufheap*' -o -name 'libgralloc*' -o -name 'libion*' \) 2>/dev/null | head -20
  echo "-- DBY 上是否可能存在 /dev/dma_heap？看内核 config --"
  grep -E 'CONFIG_(DMABUF_HEAPS|ION)=' "$K/.config" 2>/dev/null
} >> "$EX/hvgr-details.txt"

echo
echo "=== 5) render_service_base / render_service 是否直接做 EGL/Vulkan 初始化（符号/字符串顺序）===" | tee "$EX/render-egl-strings.txt"
{
  for f in "$S/lib64/librender_service_base.z.so" "$S/lib64/librender_service.z.so"; do
    echo "-- $(basename "$f")"
    strings -a -n 6 "$f" | grep -iE 'egl|vulkan|gpu|RSEgl|RSGPU|drawing|render thread|RenderThread|init' | head -80
  done
} >> "$EX/render-egl-strings.txt"
echo done
