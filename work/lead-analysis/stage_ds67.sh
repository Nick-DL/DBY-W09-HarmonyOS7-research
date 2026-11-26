#!/system/bin/sh
cp /cache/h7-bringup/h7-kmsg-ds.txt /data/local/tmp/k67.txt 2>/dev/null
cp /cache/h7-bringup/h7-snap-ds.txt /data/local/tmp/sn67.txt 2>/dev/null
cp /cache/h7-bringup/preinit-status.txt /data/local/tmp/st67.txt 2>/dev/null
chmod 644 /data/local/tmp/k67.txt /data/local/tmp/sn67.txt /data/local/tmp/st67.txt 2>/dev/null
echo "kmsg SAMGR/ServiceStart:"
grep -a -c SAMGR /data/local/tmp/k67.txt 2>/dev/null
grep -a -c ServiceStart /data/local/tmp/k67.txt 2>/dev/null
ls -l /data/local/tmp/k67.txt /data/local/tmp/sn67.txt
