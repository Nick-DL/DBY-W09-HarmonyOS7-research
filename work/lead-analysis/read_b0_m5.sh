#!/system/bin/sh
echo "=== b0-status ==="
cat /cache/h7-bringup/b0-status.txt 2>/dev/null | strings
echo "=== b0-runner.log tail ==="
strings /cache/h7-bringup/b0-runner.log 2>/dev/null | tail -30
echo "=== b0-samgr / hdf logs ==="
for f in b0-samgr.log b0-hdf_devmgr.log; do echo "-- $f"; strings "/cache/h7-bringup/$f" 2>/dev/null | head -8; done
echo "=== samgr/hdf in kmsg ==="
strings /cache/h7-bringup/h7-kmsg-ds.txt 2>/dev/null | grep -a -E 'samgr|SAMGR|hdf_devmgr|hdf_devhost' | tail -20
