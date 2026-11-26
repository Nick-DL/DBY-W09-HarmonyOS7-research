#!/bin/bash
set -u
W=/var/tmp/h7-abi-audit
S=$W/mnt-system
echo "=== / top-level ==="
ls -la "$S"
echo "=== /usr ==="
ls -la "$S/usr" 2>/dev/null | head -30
echo "=== /bin ==="
ls -la "$S/bin" 2>/dev/null | head -10
echo "=== /system ==="
ls -la "$S/system" 2>/dev/null | head -25
echo "=== /system/usr ==="
ls -la "$S/system/usr" 2>/dev/null | head -20
echo "=== /lib64 vs /system/lib64 inodes ==="
stat -c '%n %i %h' "$S/lib64" "$S/system/lib64" 2>/dev/null
echo "=== /lib ==="
ls -la "$S/lib" 2>/dev/null | head -5
echo "=== /config /dev /data /vendor /chip_prod /cust /sys_prod ==="
ls -la "$S/config" "$S/dev" "$S/data" "$S/vendor" "$S/chip_prod" "$S/cust" 2>/dev/null
echo "=== /etc sample ==="
ls -la "$S/etc" 2>/dev/null | head -40
echo "=== sbin? ==="
ls -la "$S/sbin" 2>/dev/null | head
echo "=== vendor image root ==="
ls -la "$W/mnt-vendor"
echo "=== vendor /bin listing ==="
ls -la "$W/mnt-vendor/bin" 2>/dev/null | head -40
