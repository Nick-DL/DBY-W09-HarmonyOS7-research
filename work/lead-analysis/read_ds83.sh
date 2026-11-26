#!/system/bin/sh
echo "=== root-svc-status.log ==="
cat /cache/h7-bringup/root-svc-status.log 2>/dev/null | strings
echo "=== root-composer.log / root-allocator.log ==="
for f in root-composer.log root-allocator.log; do echo "-- $f"; strings "/cache/h7-bringup/$f" 2>/dev/null | head -10; done
echo "=== kmsg hdf/composer/allocator lines ==="
strings /cache/h7-bringup/h7-kmsg-ds.txt 2>/dev/null | grep -a -i -E 'hdf|composer|allocator|vdi|drm|mali' | tail -25
