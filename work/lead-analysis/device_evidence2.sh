#!/system/bin/sh
# Evidence collection after the R1 boot loop (read-only).
echo "=== mounts mentioning log/misc ==="
grep -E 'log|misc' /proc/mounts
echo "=== /log contents ==="
ls -la /log 2>&1 | head -30
echo "=== /log recursive files (depth 2) ==="
find /log -maxdepth 2 -type f 2>/dev/null | head -40
echo "=== partition sizes ==="
ls -l /dev/block/by-name/bootfail_info /dev/block/by-name/rrecord /dev/block/by-name/misc /dev/block/by-name/log
echo "=== misc first 512 bytes ==="
dd if=/dev/block/by-name/misc bs=512 count=1 2>/dev/null | xxd | head -12
echo "=== misc at 64KB (unused area) ==="
dd if=/dev/block/by-name/misc bs=4096 skip=16 count=2 2>/dev/null | xxd | head -8
echo "=== dump bootfail_info / rrecord for host comparison ==="
dd if=/dev/block/by-name/bootfail_info of=/data/local/tmp/bfi.img bs=1M 2>/dev/null
dd if=/dev/block/by-name/rrecord of=/data/local/tmp/rrecord.img bs=1M 2>/dev/null
sha256sum /data/local/tmp/bfi.img /data/local/tmp/rrecord.img
echo "=== cmdline bootfailno ==="
tr ' ' '\n' < /proc/cmdline | grep -E 'bootfail|enter_recovery|reboot_reason|reset_type'
