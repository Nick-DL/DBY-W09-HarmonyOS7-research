#!/system/bin/sh
cp /cache/h7-bringup/h7-ds.log /data/local/tmp/h7ds31.log 2>/dev/null
chmod 644 /data/local/tmp/h7ds31.log 2>/dev/null
echo "=== drm2 lines ==="
grep -a 'drm2' /data/local/tmp/h7ds31.log 2>/dev/null | head -60
echo "=== fb lines ==="
grep -a -E 'fb |fb0|drm ' /data/local/tmp/h7ds31.log 2>/dev/null | head -40
echo "=== tail of mlog ==="
tail -c 3000 /data/local/tmp/h7ds31.log 2>/dev/null | tr -c '[:print:]\n' ' ' | head -60
