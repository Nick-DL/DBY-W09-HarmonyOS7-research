#!/system/bin/sh
# Raw userdata superblock bytes (Android side, read-only dd).
set -u
echo "=== offset 1024, 32 bytes ==="
dd if=/dev/block/by-name/userdata bs=1 skip=1024 count=32 2>/dev/null | od -A x -t x1
echo "=== offset 0, 32 bytes ==="
dd if=/dev/block/by-name/userdata bs=1 skip=0 count=32 2>/dev/null | od -A x -t x1
echo "=== offset 5120, 32 bytes (SB1) ==="
dd if=/dev/block/by-name/userdata bs=1 skip=5120 count=32 2>/dev/null | od -A x -t x1
echo "=== first 1024 bytes md5-ish: strings ==="
dd if=/dev/block/by-name/userdata bs=1024 count=1 2>/dev/null | od -A x -t x1 | head -5
