#!/system/bin/sh
cp /cache/h7-bringup/h7-ds.log /data/local/tmp/h7ds38.log 2>/dev/null
cp /cache/h7-bringup/fb-snap.ppm /data/local/tmp/fb38.ppm 2>/dev/null
cp /cache/h7-bringup/h7-kmsg-ds.txt /data/local/tmp/k38.txt 2>/dev/null
chmod 644 /data/local/tmp/h7ds38.log /data/local/tmp/fb38.ppm /data/local/tmp/k38.txt 2>/dev/null
ls -l /data/local/tmp/h7ds38.log /data/local/tmp/fb38.ppm
echo "=== display path keywords ==="
grep -a -E "legacy setcrtc|atomic planes|nomode pair|fallback legacy|drm display ready|planes_ok|drm2 pair ret" /data/local/tmp/h7ds38.log 2>/dev/null | tail -20
