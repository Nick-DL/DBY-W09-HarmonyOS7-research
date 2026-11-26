#!/system/bin/sh
cp /cache/h7-bringup/h7-kmsg-ds.txt /data/local/tmp/k71.txt 2>/dev/null
chmod 644 /data/local/tmp/k71.txt 2>/dev/null
echo "=== parse/cfg/service-error lines ==="
grep -a -i -E 'parse|cfg|Service error|Invalid|h7test|h7bringup' /data/local/tmp/k71.txt 2>/dev/null | grep -a 'pid=1' | tail -40
