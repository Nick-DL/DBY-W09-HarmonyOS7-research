#!/bin/bash
# task-20 recon2: fake-node injection, render trace, maleoon/squid surface, panic_on_oops.
set -u
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
OUT=$P/work/graphics-line/static-re
EV=$OUT/evidence
SYS=/var/tmp/w10sys/system
VEN=/var/tmp/w10mnt-vendor
CHIP=/var/tmp/w10mnt-chip_prod
{
echo '=== A) graphics-vdi injection node table ==='
find "$P/work/graphics-vdi" -type f 2>/dev/null | head -20
for f in $(find "$P/work/graphics-vdi" -name '*.c' -o -name '*.h' -o -name '*.md' 2>/dev/null | head -10); do
  echo "--- $f"
  grep -nE 'mknod|"/dev/|/dev/|ioctl|mmap|dma_heap|mali|hvgr|dri|ion' "$f" 2>/dev/null | head -25
done
echo
echo '=== B) render_trace source + logs ==='
sed -n '1,120p' "$P/work/graphics-line/lead-render-trace/render_trace.c" 2>/dev/null
echo '--- trace logs in outputs/work ---'
find "$P/outputs" "$P/work" -iname '*trace*log*' -o -iname '*render*trace*' 2>/dev/null | grep -v '/work/graphics-line/lead-render-trace/' | head -20
echo
echo '=== C) libmaleoon_v300.so: /dev nodes + key symbols ==='
M=$VEN/lib64/passthrough/libmaleoon_v300.so
strings -a "$M" | grep -aE '^/dev/|/dev/[a-z]|mali|hvgr|dma_heap|/dev/ion|kgsl|drm|fb0|scene_ctrl|perf_ctrl' | sort -u | head -60
echo '--- NEEDED:'; readelf -d "$M" | grep NEEDED | sed 's/.*\[//;s/\]//' | tr '\n' ' '; echo
echo '--- dynsym ioctl/open wrappers:'; readelf --dyn-syms "$M" 2>/dev/null | grep -E 'UND.*(ioctl|open|mmap|drm|ion|dma)' | head -20
echo
echo '=== D) libsquid.so (Vulkan ICD): nodes/symbols ==='
Q=$VEN/lib64/passthrough/libsquid.so
[ -f "$Q" ] && { strings -a "$Q" | grep -aE '^/dev/|hvgr|mali|drm|kgsl|dma_heap' | sort -u | head -30; readelf -d "$Q" | grep NEEDED | sed 's/.*\[//;s/\]//' | tr '\n' ' '; echo; }
echo
echo '=== E) vulkan ICD json ==='
find "$VEN" -name 'vulkan_driver_v350.json' -exec cat {} \; 2>/dev/null | head -20
echo
echo '=== F) H7 init.cfg panic_on_oops / panic sysctls ==='
grep -nE 'panic|oops|hung_task' "$P/work/lead-analysis/kernel-gap/data/h7-init.cfg" 2>/dev/null | head -20
echo
echo '=== G) H7 libEGL wrapper: property/load path strings ==='
strings -a "$SYS/lib64/libEGL.so" | grep -aE '^persist|^debug|^ohos|libEGL|libGLES|mesa|vendor|property|/vendor|/system|\.so' | sort -u | head -40
echo
echo '=== H) DBY kernel cmdline panic-related (from boot.img parse) ==='
grep -o 'androidboot[^ ]*' "$P/outputs/baseline-20261107/kernel.txt" 2>/dev/null | head
grep -oE 'panic_on_oops[^ ]*|oops=[^ ]*|panic=[^ ]*' "$P/work/current-kallsyms.txt" 2>/dev/null | head
} > "$EV/03-recon2.txt" 2>&1
echo "wrote $EV/03-recon2.txt"
wc -l "$EV/03-recon2.txt"
