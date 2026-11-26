#!/bin/bash
# On-device checks run through adb push + sh (avoids PowerShell quoting issues).
set -u
echo "=== filesystem tools ==="
command -v mke2fs mkfs.ext4 losetup dd sha256sum 2>/dev/null
ls -l /system/bin/mke2fs /system/bin/mkfs.ext4 2>/dev/null
echo "=== cmdline flags ==="
tr ' ' '\n' < /proc/cmdline | grep -E 'bootfail|recovery|dtbo|verifiedboot|boot_detector' || true
echo "=== loop sysfs ==="
cat /sys/class/block/loop0/dev 2>/dev/null || echo "no loop0 in sysfs"
ls -l /dev/loop0 /dev/loop-control 2>/dev/null || echo "no loop nodes"
echo "=== block devices present under /dev/block ==="
ls /dev/block/ | head -20
echo "=== module list ==="
cat /proc/modules 2>/dev/null | head -20
echo "=== filesystems ==="
cat /proc/filesystems | tr '\n' ' '
echo
echo "=== free space ==="
df -h /data /cache 2>/dev/null
