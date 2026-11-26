#!/system/bin/sh
cp /cache/h7-bringup/h7-ds.log /data/local/tmp/h7-ds.log 2>/dev/null
chmod 644 /data/local/tmp/h7-ds.log 2>/dev/null
cp /cache/h7-bringup/fb-snap.ppm /data/local/tmp/fb-snap.ppm 2>/dev/null
chmod 644 /data/local/tmp/fb-snap.ppm 2>/dev/null
ls -l /data/local/tmp/h7-ds.log /data/local/tmp/fb-snap.ppm 2>&1
echo "=== fb lines ==="
grep -a -E "fb |fb0|preinit.*fb" /data/local/tmp/h7-ds.log 2>/dev/null | tail -30
