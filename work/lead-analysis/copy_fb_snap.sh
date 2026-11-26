#!/system/bin/sh
cp /cache/h7-bringup/fb-snap.ppm /data/local/tmp/fb-snap.ppm 2>/dev/null
chmod 644 /data/local/tmp/fb-snap.ppm 2>/dev/null
ls -l /data/local/tmp/fb-snap.ppm 2>&1
head -c 24 /data/local/tmp/fb-snap.ppm 2>/dev/null | od -c | head -3
