#!/system/bin/sh
cp /cache/h7-bringup/probe-ds72.log /data/local/tmp/probe-ds72.log 2>/dev/null
cp /cache/h7-bringup/probe-*.log /data/local/tmp/ 2>/dev/null
ls -l /data/local/tmp/probe* 2>/dev/null
echo "=== probe log ==="
cat /data/local/tmp/probe-ds72.log 2>/dev/null
