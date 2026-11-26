#!/system/bin/sh
echo "=== root-svc-status.log ==="
cat /cache/h7-bringup/root-svc-status.log 2>/dev/null | strings
echo "=== root-samgr.log / root-hdf.log ==="
for f in root-samgr.log root-hdf.log; do echo "-- $f"; strings "/cache/h7-bringup/$f" 2>/dev/null | head -6; done
echo "=== kmsg samgr/hdf lines ==="
strings /cache/h7-bringup/h7-kmsg-ds.txt 2>/dev/null | grep -a -E 'SAMGR:|samgr|cache.sa|bootevent.samgr|hdf_devmgr|HDF' | tail -20
