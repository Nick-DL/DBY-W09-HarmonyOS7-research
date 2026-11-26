#!/system/bin/sh
cp /cache/h7-bringup/h7-kmsg-ds.txt /data/local/tmp/k62.txt 2>/dev/null
cp /cache/h7-bringup/h7-snap-ds.txt /data/local/tmp/snap62.txt 2>/dev/null
cp /cache/h7-bringup/preinit-status.txt /data/local/tmp/st62.txt 2>/dev/null
chmod 644 /data/local/tmp/k62.txt /data/local/tmp/snap62.txt /data/local/tmp/st62.txt 2>/dev/null
echo "=== status ==="
cat /data/local/tmp/st62.txt 2>/dev/null
echo "=== SAMGR ==="
grep -a SAMGR /data/local/tmp/k62.txt 2>/dev/null | head -8
echo "=== hilogd refs ==="
grep -a -c hilogd /data/local/tmp/k62.txt 2>/dev/null
echo "=== alive services in last snap ==="
tail -c 20000 /data/local/tmp/snap62.txt | grep -a -o "CH [0-9]* comm=[A-Za-z_0-9.-]*" | head -20
ls -l /data/local/tmp/k62.txt
