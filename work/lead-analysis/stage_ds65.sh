#!/system/bin/sh
cp /cache/h7-bringup/fb-snap.ppm /data/local/tmp/fb65.ppm 2>/dev/null
cp /cache/h7-bringup/h7-snap-ds.txt /data/local/tmp/sn65.txt 2>/dev/null
cp /cache/h7-bringup/preinit-status.txt /data/local/tmp/st65.txt 2>/dev/null
chmod 644 /data/local/tmp/fb65.ppm /data/local/tmp/sn65.txt /data/local/tmp/st65.txt 2>/dev/null
ls -l /data/local/tmp/fb65.ppm /data/local/tmp/sn65.txt
