#!/system/bin/sh
cp /cache/h7-bringup/h7-ds.log /data/local/tmp/h7-ds.log 2>/dev/null
chmod 644 /data/local/tmp/h7-ds.log 2>/dev/null
echo "=== drm/fb lines ==="
grep -a -E "drm|fb " /data/local/tmp/h7-ds.log 2>/dev/null | tail -40
