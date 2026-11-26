#!/bin/bash
# task-20: final evidence — full sde/ BUG_ON audit, ion fallback check, H7 GBM/drm users.
set -u
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
EV=$P/work/graphics-line/static-re/evidence
SRC=/var/tmp/matepad11-kernel4-h7src
SYS=/var/tmp/w10sys/system
VEN=/var/tmp/w10mnt-vendor
{
echo '=== 1) BUG_ON/panic() in full techpack/display/msm (incl sde/ subdir) ==='
grep -rcE 'BUG_ON|panic\(' "$SRC/techpack/display/msm" --include='*.c' 2>/dev/null | grep -v ':0$' | sort -t: -k2 -rn | head -20
echo
echo '--- BUG_ON samples in sde/*.c ---'
for f in $(grep -rlE 'BUG_ON' "$SRC/techpack/display/msm/sde" --include='*.c' 2>/dev/null); do
  echo "--- $(basename "$f")"; grep -nE 'BUG_ON|panic\(' "$f" | head -6
done
echo
echo '=== 2) sde_dir existence + counts ==='
ls "$SRC/techpack/display/msm/sde" 2>/dev/null | head -10
echo
echo '=== 3) H7 libdmabufheap: dma_heap only or ion fallback? ==='
D=$SYS/lib64/chipset-sdk-sp/libdmabufheap.z.so
strings -a "$D" | head -40
echo '--- dynsyms:'; readelf --dyn-syms "$D" 2>/dev/null | grep -E 'GLOBAL.*(Dmabuf|Heap|ion)' | head -20
echo
echo '=== 4) which H7 graphics libs mention /dev/graphics/fb0, /dev/fb0, /dev/ion, /dev/kgsl ==='
for tok in '/dev/graphics/fb0' '/dev/fb0' '/dev/ion' '/dev/kgsl' 'kgsl' 'dma_heap' 'hvgr'; do
  echo "--- $tok"
  grep -rla --include='*.so' --include='*.so.*' -- "$tok" "$SYS/lib64" "$VEN/lib64" 2>/dev/null | head -8
done
echo
echo '=== 5) H7 render_service binary + librender_service_base: DRM/EGL/display NEEDED or dlopen names ==='
for f in "$SYS/bin/render_service" "$SYS/lib64/librender_service_base.z.so" "$SYS/lib64/librender_service.z.so"; do
  echo "--- $(basename "$f")"
  strings -a "$f" | grep -aE 'libEGL|libGLES|libgallium|libmali|maleoon|libvulkan|libdrm|hdmi|composer|display_engine|dma_heap|/dev/(dri|mali|hvgr|kgsl|fb0)' | sort -u | head -30
done
echo
echo '=== 6) DBY kernel: panic_on_oops handling & panic() in graphics drivers (system-wide grep) ==='
grep -rn 'panic_on_oops' "$SRC/kernel/panic.c" "$SRC/kernel/sysctl.c" 2>/dev/null | head -10
grep -rn 'panic(' "$SRC/techpack/display/msm" "$SRC/drivers/gpu/msm" "$SRC/drivers/staging/android/ion" 2>/dev/null | head -15
} > "$EV/10-final-audit.txt" 2>&1
echo "wrote $EV/10-final-audit.txt"
wc -l "$EV/10-final-audit.txt"
