#!/system/bin/sh
cp /cache/h7-bringup/preinit-status.txt /data/local/tmp/prestatus.txt 2>/dev/null
cp /cache/h7-bringup/h7-kmsg-ds.txt /data/local/tmp/54kmsg.txt 2>/dev/null
chmod 644 /data/local/tmp/prestatus.txt /data/local/tmp/54kmsg.txt 2>/dev/null
echo "=== preinit-status ==="
cat /data/local/tmp/prestatus.txt 2>/dev/null
echo "=== H7KICK marker ==="
grep -a -c H7KICK /data/local/tmp/54kmsg.txt 2>/dev/null
grep -a H7KICK /data/local/tmp/54kmsg.txt 2>/dev/null | head -3
ls -l /data/local/tmp/prestatus.txt /data/local/tmp/54kmsg.txt
