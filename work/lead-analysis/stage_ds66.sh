#!/system/bin/sh
cp /cache/h7-bringup/h7-snap-ds.txt /data/local/tmp/sn66.txt 2>/dev/null
cp /cache/h7-bringup/preinit-status.txt /data/local/tmp/st66.txt 2>/dev/null
chmod 644 /data/local/tmp/sn66.txt /data/local/tmp/st66.txt 2>/dev/null
ls -l /cache/h7hook.log 2>/dev/null
ls -l /data/local/tmp/sn66.txt
