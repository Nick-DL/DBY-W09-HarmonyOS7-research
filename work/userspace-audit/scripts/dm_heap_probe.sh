#!/bin/bash
set -u
B=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
W=/var/tmp/h7-abi-audit
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
C=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/kernel.config
if ! mountpoint -q "$W/mnt-system"; then mount -t erofs -o loop,ro "$B/system.img" "$W/mnt-system" 2>/dev/null; fi
if ! mountpoint -q "$W/mnt-vendor"; then mount -t erofs -o loop,ro "$B/vendor.img" "$W/mnt-vendor" 2>/dev/null; fi
echo "=== dm/loop/configfs/pstore/quota configs ==="
grep -E '^CONFIG_(BLK_DEV_DM|DM_SNAPSHOT|DM_LINEAR|DM_CRYPT|DM_VERITY|DM_VERITY_AVB|BLK_DEV_LOOP|CONFIGFS_FS|PSTORE|QUOTA|F2FS_QUOTA|F2FS_FS|F2FS_CHECK_FS|EXT4_FS|EXT4_USE_FOR_EXT2|EROFS_FS)' "$C"
echo
echo "=== H7 dmabufheap / allocator libs ==="
grep -E 'libdmabufheap|liballocator|libnative_buffer|libdisplay_buffer_hdi' "$D/evidence/listings/system-full.txt" "$D/evidence/listings/vendor-full.txt" 2>/dev/null | head -20
mkdir -p "$D/elf/system/lib64/chipset-sdk-sp"
cp -f "$W/mnt-system/system/lib64/chipset-sdk-sp/libdmabufheap.z.so" "$D/elf/system/lib64/chipset-sdk-sp/libdmabufheap.z.so" 2>/dev/null
if [ -e "$W/mnt-vendor/lib64/liballocator_driver.z.so" ]; then cp -f "$W/mnt-vendor/lib64/liballocator_driver.z.so" "$D/elf/vendor/lib64/" ; fi
for f in $(find "$W/mnt-vendor/lib64" -maxdepth 1 -name 'liballocator*' 2>/dev/null | head -3); do cp -f "$f" "$D/elf/vendor/lib64/"; done
echo "=== libdmabufheap strings ==="
strings -a -n 4 "$D/elf/system/lib64/chipset-sdk-sp/libdmabufheap.z.so" | head -60
echo "=== liballocator driver strings ==="
for f in "$D"/elf/vendor/lib64/liballocator*.so; do [ -e "$f" ] || continue; echo "--- $f"; strings -a -n 5 "$f" | grep -iE '/dev/|dma_heap|ion|dmabuf|heap|mmap|ioctl' | sort -u | head -30; done
echo "=== dmabufheap proc/driver evidence on device (read via adb later separately) ==="
echo "=== H7 graph stack: libEGL_mesa present? mali? ==="
grep -E 'libEGL|libGLES|libmali|libgbm|libvulkan' "$D/evidence/listings/system-full.txt" "$D/evidence/listings/vendor-full.txt" 2>/dev/null | head -20
