#!/system/bin/sh
set -u
python3 -c 1 2>/dev/null
echo -n 'HOSTTEST-MISC-1M-OK' > /data/local/tmp/hosttest.txt
dd if=/data/local/tmp/hosttest.txt of=/dev/block/by-name/misc bs=1 seek=1048576 conv=notrunc,fsync 2>/dev/null
sync
echo '--- readback 32 bytes at 1MiB ---'
dd if=/dev/block/by-name/misc bs=1 skip=1048576 count=32 2>/dev/null | xxd
echo '--- zero it back ---'
dd if=/dev/zero of=/dev/block/by-name/misc bs=4096 seek=256 count=1 conv=notrunc,fsync 2>/dev/null
sync
dd if=/dev/block/by-name/misc bs=1 skip=1048576 count=16 2>/dev/null | xxd
