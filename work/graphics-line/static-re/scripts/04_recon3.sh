#!/bin/bash
# task-20 recon3: fake-node tables in current harness/boot images, ds87 artifacts,
# EGL loader decision, mesa backend, libsurface buffer path.
set -u
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
OUT=$P/work/graphics-line/static-re
EV=$OUT/evidence
SYS=/var/tmp/w10sys/system
VEN=/var/tmp/w10mnt-vendor
{
echo '=== A) all fake-node / mknod tables in current test stack (boot-image, harness-v2, graphics-vdi, graphics-line) ==='
for d in "$P/work/boot-image" "$P/work/harness-v2" "$P/work/graphics-vdi" "$P/work/graphics-line"; do
  [ -d "$d" ] || continue
  grep -rlnE 'mknod|S_IFCHR|/dev/hvgr|/dev/mali|dma_heap|scene_ctrl|hisi_perf_ctrl|dpu_cmdlist|gfx_|/dev/kgsl|/dev/ion' "$d" --include='*.c' --include='*.h' --include='*.sh' --include='*.py' 2>/dev/null | head -20
done
echo
echo '--- explicit mknod lines (unique device paths) ---'
grep -rhoE 'mknod[a-z_]*\("[^"]+"[^)]*\)|"/dev/[A-Za-z0-9_.-]+"[^;]*S_IFCHR[^;]*' \
  "$P/work/boot-image" "$P/work/harness-v2" "$P/work/graphics-vdi" "$P/work/graphics-line" \
  --include='*.c' --include='*.h' --include='*.sh' --include='*.py' 2>/dev/null | sort -u | head -120
echo
echo '=== B) ds87/harness builds + trace assets (recent) ==='
ls -la "$P/work/harness-v2/build/" 2>/dev/null | tail -10
find "$P/work/harness-v2" -maxdepth 4 -name 'librender_trace.so' -o -maxdepth 4 -name '*render*trace*' 2>/dev/null | head
echo '--- files modified in last 6h under outputs/work (top 40) ---'
find "$P/outputs" "$P/work" -type f -newermt '2026-11-08 17:30' 2>/dev/null | grep -vE '/work/graphics-line/static-re/|/\.git/' | head -60
echo
echo '=== C) render-trace.log / ds8x run logs ==='
find "$P/outputs" "$P/work" \( -name 'render-trace.log' -o -name '*ds87*' -o -name '*ds88*' -o -name '*ds89*' -o -name '*render_trace*' \) 2>/dev/null | head -30
echo
echo '=== D) H7 libsurface buffer allocation path (NEEDED + key strings) ==='
F=$SYS/lib64/chipset-sdk-sp/libsurface.z.so
readelf -d "$F" | grep NEEDED | sed 's/.*\[//;s/\]//' | tr '\n' ' '; echo
strings -a "$F" | grep -aE 'dma_heap|/dev/ion|dmabuf|gralloc|buffer_hdi|display_buffer|mmap|MapBuffer|ION' | sort -u | head -30
echo
echo '=== E) Mesa gallium backend contents ==='
G=$SYS/lib64/libgallium-25.0.1.so
strings -a "$G" | grep -aE 'kgsl|freedreno|adreno|msm|panfrost|kms_swrast|swrast|virgl|zink|dri2|kopper|libdrm|/dev/dri' | sort -u | head -30
echo
echo '=== F) H7 EGL wrapper vendor selection (strings around LoadVendorDriver) ==='
E=$SYS/lib64/libEGL.so
strings -a "$E" | grep -aE 'persist\.|debug\.|vendor|loader|driver|graphic|Maleoon|Mesa|mesa|EGL_|LoadVendor' | sort -u | head -40
echo
echo '=== G) H7 libdrm.so real content check (standard libdrm?) ==='
D=$SYS/lib64/chipset-sdk/libdrm.so
readelf --dyn-syms "$D" 2>/dev/null | grep -cE 'drmIoctl|drmOpen|drmModeAddFB' 
strings -a "$D" | grep -aE 'drmModeAtomic|drmModeSetCrtc|drmModeAddFB|drmPrimeHandle|drmSyncobj|/dev/dri' | sort -u | head -20
} > "$EV/04-recon3.txt" 2>&1
echo "wrote $EV/04-recon3.txt"
wc -l "$EV/04-recon3.txt"
