#!/system/bin/sh
# Collect H7 C3 logs after hang (read-only).
set -u
echo "=== cache dir ==="
ls -la /cache/h7-bringup/
echo "=== hashes ==="
sha256sum /dev/block/by-name/boot /dev/block/by-name/ramdisk /dev/block/by-name/dtbo /dev/block/by-name/recovery_ramdisk
echo "=== cmdline flags ==="
tr ' ' '\n' < /proc/cmdline | grep -E 'bootfailno|enter_recovery|reboot_reason'
echo "=== misc stage log (skip 16, cat strings) ==="
dd if=/dev/block/by-name/misc bs=4096 skip=16 count=4 2>/dev/null | strings | head -60
