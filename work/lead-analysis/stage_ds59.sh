#!/system/bin/sh
cp /cache/h7-bringup/h7-kmsg-ds.txt /data/local/tmp/k59.txt 2>/dev/null
cp /cache/h7-bringup/h7-snap-ds.txt /data/local/tmp/snap59.txt 2>/dev/null
chmod 644 /data/local/tmp/k59.txt /data/local/tmp/snap59.txt 2>/dev/null
echo "=== H7KILL lines ==="
grep -a H7KILL /data/local/tmp/k59.txt 2>/dev/null | head -40
echo "=== count ==="
grep -a -c H7KILL /data/local/tmp/k59.txt 2>/dev/null
ls -l /data/local/tmp/k59.txt /data/local/tmp/snap59.txt
