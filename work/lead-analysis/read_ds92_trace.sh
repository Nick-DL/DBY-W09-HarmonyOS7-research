#!/system/bin/sh
cp /cache/h7-bringup/render-trace.log /data/local/tmp/rt92.log 2>/dev/null
cp /cache/h7-bringup/preinit-status.txt /data/local/tmp/st92.txt 2>/dev/null
chmod 644 /data/local/tmp/rt92.log /data/local/tmp/st92.txt 2>/dev/null
echo "=== trace lines ==="
wc -l /data/local/tmp/rt92.log 2>/dev/null
echo "=== last 80 ==="
tail -80 /data/local/tmp/rt92.log 2>/dev/null
echo "=== mask statuses ==="
grep -a -E 'mask_' /data/local/tmp/st92.txt 2>/dev/null | tail -10
