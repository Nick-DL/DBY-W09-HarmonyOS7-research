#!/system/bin/sh
# Pull the misc log ring [1 MiB, 1.5 MiB) and other C7 logs (read-only).
set -u
dd if=/dev/block/by-name/misc of=/data/local/tmp/misc-ring.bin bs=4096 skip=256 count=128 2>/dev/null
ls -l /data/local/tmp/misc-ring.bin
sha256sum /data/local/tmp/misc-ring.bin
ls -l /cache/h7-bringup/
echo "=== ring strings (first 120 lines) ==="
strings -a /data/local/tmp/misc-ring.bin | head -120
