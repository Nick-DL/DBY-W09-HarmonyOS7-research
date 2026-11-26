#!/system/bin/sh
cp /cache/h7-bringup/preinit-status.txt /data/local/tmp/st64.txt 2>/dev/null
cp /cache/h7-bringup/h7-kmsg-ds.txt /data/local/tmp/k64.txt 2>/dev/null
cp /cache/h7-bringup/hilog.bin /data/local/tmp/h64.bin 2>/dev/null
cp /cache/h7-bringup/h7-snap-ds.txt /data/local/tmp/sn64.txt 2>/dev/null
chmod 644 /data/local/tmp/st64.txt /data/local/tmp/k64.txt /data/local/tmp/h64.bin /data/local/tmp/sn64.txt 2>/dev/null
echo "=== status ==="
cat /data/local/tmp/st64.txt 2>/dev/null
ls -l /data/local/tmp/st64.txt /data/local/tmp/k64.txt /data/local/tmp/h64.bin /data/local/tmp/sn64.txt
