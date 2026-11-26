#!/bin/bash
# Refresh: mount images, copy all extracted evidence to D, parse HCB, rescan syscalls.
set -u
BASE=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
W=/var/tmp/h7-abi-audit
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
AUD=$D
mount_ro() { if mountpoint -q "$2"; then return 0; fi; mkdir -p "$2"; mount -t erofs -o loop,ro "$1" "$2" 2>/dev/null; }
mount_ro "$BASE/system.img" "$W/mnt-system"
mount_ro "$BASE/vendor.img" "$W/mnt-vendor"
mount_ro "$BASE/chip_prod.img" "$W/mnt-chip_prod"
mount_ro "$BASE/sys_prod.img" "$W/mnt-sys_prod"

echo "=== copy new ELFs to D ==="
mkdir -p "$D/elf"
cp -rn "$W/elf/." "$D/elf/" 2>/dev/null
echo "D elf count: $(find "$D/elf" -type f | wc -l)"
echo "=== copy config trees to D ==="
mkdir -p "$D/evidence/config-trees"
cp -rn "$W/cfg/." "$D/evidence/config-trees/" 2>/dev/null
echo "cfg files: $(find "$D/evidence/config-trees" -type f | wc -l)"
echo "=== HDF hcb + devhost configs ==="
mkdir -p "$D/evidence/hdf"
cp -a "$W/mnt-chip_prod/etc/hdfconfig/hdf_default.hcb" "$D/evidence/hdf/" 2>/dev/null
cp -a "$W/mnt-chip_prod/etc/init/hdf_devhost" "$D/evidence/hdf/" 2>/dev/null
cp -a "$W/mnt-chip_prod/etc/hdfconfig/audio_effect.json" "$D/evidence/hdf/" 2>/dev/null
cp -a "$W/mnt-vendor/etc/init" "$D/evidence/config-trees/vendor-etc-init" 2>/dev/null
cp -a "$W/mnt-vendor/etc/hdfconfig" "$D/evidence/config-trees/vendor-etc-hdfconfig" 2>/dev/null
ls -la "$D/evidence/hdf" | head
echo "=== parse hdf_default.hcb ==="
python3 "$D/scripts/parse_hcb.py" "$W/mnt-chip_prod/etc/hdfconfig/hdf_default.hcb" > "$D/evidence/hdf/hdf_default-hosts.txt" 2>&1
wc -l "$D/evidence/hdf/hdf_default-hosts.txt"
echo "=== strings of display/input hdf drivers -> /dev, drm, platform ==="
rm -f "$D/evidence/hdf/display-input-strings.txt"
for f in "$W/elf/vendor/lib64/libdisplay_composer_vdi_impl.z.so" \
         "$W/elf/vendor/lib64/libhdi_input_udriver.z.so" \
         "$W/elf/vendor/lib64/libhw_touchscreen.default.so" \
         "$W/elf/vendor/lib64/libhwdisplay_driver.z.so" \
         "$W/elf/vendor/lib64/libdisplay_composer_driver_1.0.z.so" \
         "$W/elf/vendor/lib64/libcomposer_buffer_cache.z.so" \
         "$W/elf/system/lib64/libhdf_platform.z.so" \
         "$W/elf/vendor/bin/hdf_devhost"; do
  [ -e "$f" ] || continue
  echo "######## $f" >> "$D/evidence/hdf/display-input-strings.txt"
  strings -a -n 5 "$f" | grep -E '/dev/|/sys/|/proc/|drm|DRM|kgsl|mali|mali0|ion|dma_heap|dma-buf|hdf_|dev_mgr|platform|ioctl|mmap|VDI|composer|display|touchscreen|input' | sort -u | head -80 >> "$D/evidence/hdf/display-input-strings.txt"
done
wc -l "$D/evidence/hdf/display-input-strings.txt"
echo "=== rescan syscalls ==="
bash "$D/scripts/run_scan.sh" | tail -8
python3 "$D/scripts/summarize_scan.py" > "$D/evidence/syscall-summary-detail.txt" 2>&1
echo "=== done ==="
