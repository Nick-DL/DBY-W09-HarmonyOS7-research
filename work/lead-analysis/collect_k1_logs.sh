#!/system/bin/sh
# Collect H7/C5/K1 logs from cache (read-only).
set -u
echo "=== cache dir ==="
ls -la /cache/h7-bringup/ 2>&1
echo "=== firststage (strings) ==="
strings -a /cache/h7-bringup/h7-firststage.log 2>/dev/null | head -80
echo "=== snap3 tail ==="
tail -60 /cache/h7-bringup/h7-snap3.txt 2>/dev/null
echo "=== kmsg3 tail ==="
tail -80 /cache/h7-bringup/h7-kmsg3.txt 2>/dev/null
echo "=== misc stage log ==="
dd if=/dev/block/by-name/misc bs=4096 skip=16 count=8 2>/dev/null | strings | head -60
echo "=== partition hashes ==="
sha256sum /dev/block/by-name/boot /dev/block/by-name/ramdisk /dev/block/by-name/dtbo /dev/block/by-name/recovery /dev/block/by-name/recovery_ramdisk
