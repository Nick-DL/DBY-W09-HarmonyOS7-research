#!/bin/bash
# Last facts: display buffer allocation path, input adapter, qemu availability,
# H7 sa_main / service binaries, DBY partition/uevent facts.
set -u
SYS=/var/tmp/w10sys/system
VEN=/var/tmp/w10mnt-vendor
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-gap/data
LOG=$OUT/last-facts.txt
{
echo '=== H7 display buffer / allocator libs and their kernel paths ==='
for f in "$VEN/lib64/passthrough/indirect/libdisplay_buffer_vdi_impl.z.so" \
         "$SYS/lib64/platformsdk/libdisplay_buffer_hdi_impl.z.so" \
         "$SYS/lib64/chipset-sdk-sp/libdmabufheap.z.so"; do
  [ -f "$f" ] || { echo "absent $f"; continue; }
  echo "--- $f ($(stat -c%s "$f") B)"
  strings -a "$f" | grep -E '/dev/|dma_heap|dma_buf|ion|DMA_HEAP|ashmem|mmap' | sort -u | head -25
  echo "  NEEDED:"; readelf -d "$f" 2>/dev/null | grep NEEDED | sed 's/.*\[//;s/\]//' | tr '\n' ' '; echo
done
echo
echo '=== H7 libdmabufheap exported symbols (ABI for a userspace shim) ==='
readelf --dyn-syms "$SYS/lib64/chipset-sdk-sp/libdmabufheap.z.so" 2>/dev/null | grep -E 'GLOBAL' | head -25
echo
echo '=== H7 service launcher binaries present? ==='
ls "$SYS/bin" | grep -E '^(sa_main|foundation|window_manager|composer_host|scene_board|launcher)$'
ls "$SYS/bin" | grep -iE 'composer|render|window|scene' | head
echo
echo '=== H7 input adapter linked by which services (libhdi_input_udriver users) ==='
grep -rla 'libhdi_input_udriver' "$SYS/bin" "$SYS/lib64" "$VEN/bin" "$VEN/lib64" 2>/dev/null | head -10
echo
echo '=== H7 display composer VDI impl kernel nodes ==='
F="$SYS/lib64/libdisplay_composer_vdi_impl.z.so"
[ -f "$F" ] && strings -a "$F" | grep -E '^/dev/|drm|dpu|gfx|fb0|dma_heap' | sort -u | head -30
echo
echo '=== DBY: device nodes / uevent facts for /dev/dri and /dev/block/by-name ==='
grep -E 'CONFIG_DRM|CONFIG_QCOM_KGSL|CONFIG_UDMABUF|CONFIG_DMABUF' /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/kernel.config | head -10
echo
echo '=== qemu availability for offline verification ==='
which qemu-system-aarch64 qemu-aarch64 2>/dev/null || echo 'qemu not installed'
echo
echo '=== DBY kernel cmdline (from device capture, if any) ==='
grep -rhoE 'console=[^ ]+|androidboot[^ ]*' /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/*.txt 2>/dev/null | head -5
} > "$LOG" 2>&1
tr -d '\000' < "$LOG" > "${LOG%.txt}-clean.txt"
echo "written $LOG"
