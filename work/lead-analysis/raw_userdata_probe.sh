#!/system/bin/sh
# Read raw userdata superblock area from Android (diagnose f2fs EINVAL).
set -u
ls -l /dev/block/by-name/userdata 2>/dev/null
for off in 0 1024 4096 5120; do
  echo "--- offset $off"
  dd if=/dev/block/by-name/userdata bs=1 skip=$off count=32 2>/dev/null | od -A x -t x1z
done
echo "=== mount info ==="
grep -E 'userdata|sda40' /proc/mounts 2>/dev/null
cat /proc/partitions 2>/dev/null | grep -E 'sda40'
