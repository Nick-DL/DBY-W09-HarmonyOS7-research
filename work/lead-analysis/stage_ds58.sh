#!/system/bin/sh
cp /cache/h7-bringup/h7-snap-ds.txt /data/local/tmp/snap58.txt 2>/dev/null
cp /cache/h7-bringup/h7-kmsg-ds.txt /data/local/tmp/k58.txt 2>/dev/null
chmod 644 /data/local/tmp/snap58.txt /data/local/tmp/k58.txt 2>/dev/null
ls -l /data/local/tmp/snap58.txt /data/local/tmp/k58.txt
