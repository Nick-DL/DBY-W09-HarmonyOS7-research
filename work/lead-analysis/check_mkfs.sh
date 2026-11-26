#!/system/bin/sh
# Check image-creation tools and prepare /data + /metadata images for H7.
set -u
echo "=== tools ==="
command -v mkfs.f2fs make_f2fs mke2fs mkfs.ext4 resize2fs 2>/dev/null
ls -l /system/bin/mkfs.f2fs /system/bin/make_f2fs /system/bin/mke2fs 2>/dev/null
echo "=== existing staging ==="
ls -l /data/h7-port-test-store/ 2>/dev/null
echo "=== free space ==="
df -h /data | tail -2
