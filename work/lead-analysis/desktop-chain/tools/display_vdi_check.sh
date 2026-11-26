#!/bin/bash
set -u
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/desktop-chain/raw
V=/var/tmp/w10mnt-vendor/lib64
SYS=/var/tmp/w10sys/system

echo "=== display composer VDI impl strings (version/nodes/interfaces) ==="
for lib in "$V/libdisplay_composer_vdi_impl.z.so" "$V/libdisplay_composer_driver_1.0.z.so" "$V/libcomposer_buffer_cache.z.so"; do
  [ -f "$lib" ] || continue
  echo "##### $lib"
  strings -n 5 "$lib" 2>/dev/null | grep -aE '/dev/|/sys/|/proc/|drm|fb0|kgsl|ion|dma|hdf|lcd|composer|version' | sort -u | head -90
  echo
done

echo "=== display buffer VDI impl strings ==="
for lib in "$V/passthrough/indirect/libdisplay_buffer_vdi_impl.z.so" "$V/libdisplay_buffer_vdi_impl.z.so" "$SYS/lib64/libdisplay_composer_hdi_impl.z.so"; do
  [ -f "$lib" ] || continue
  echo "##### $lib"
  strings -n 5 "$lib" 2>/dev/null | grep -aE '/dev/|/sys/|/proc/|drm|fb0|kgsl|ion|dma|hdf|lcd|gralloc|usage|format' | sort -u | head -80
  echo
done

echo "=== H7 render_service strings: display/drm/kgsl/composer ==="
strings -n 5 "$SYS/bin/render_service" 2>/dev/null | grep -aiE 'drm|kgsl|composer|display|hdi|gpu|fb0|/dev/' | sort -u | head -60

echo
echo "=== DBY kernel tree: display/kit/dma_heap/kgsl related files ==="
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference 2>/dev/null || exit 0
git ls-tree -r --name-only HEAD 2>/dev/null | grep -iE 'lcd_kit|display_kit|huawei.*display|hdf|dma_heap|dma-buf|ion\.c|kgsl' | head -60
echo
echo "=== DBY merge_kona_defconfig: DMABUF_HEAPS/ION/KGSL/FB ==="
git show HEAD:arch/arm64/configs/merge_kona_defconfig 2>/dev/null | grep -aE 'DMABUF_HEAPS|ION|KGSL|CONFIG_FB=|CONFIG_DRM|LCD_KIT|HUAWEI.*DISPLAY|TOUCHSCREEN' | head -40
