#!/system/bin/sh
cp /cache/h7-bringup/input-bringup-status.txt /data/local/tmp/ibs3.txt 2>/dev/null
cp /cache/h7-bringup/h7-kmsg-ds.txt /data/local/tmp/k103.txt 2>/dev/null
chmod 644 /data/local/tmp/ibs3.txt /data/local/tmp/k103.txt 2>/dev/null
echo "=== input status ==="
cat /data/local/tmp/ibs3.txt 2>/dev/null
echo "=== oobe lines ==="
grep -a -E 'oobe touch|oobe start|usrdev input' /data/local/tmp/k103.txt 2>/dev/null | tail -12
