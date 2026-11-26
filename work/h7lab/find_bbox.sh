#!/system/bin/sh
echo "=== find bbox/log dirs ==="
for d in /data/vendor/bbox /data/vendor/logs /data/log /data/vendor/dss /data/hisi_logs /data/vendor/hisi_logs; do
  [ -d "$d" ] && echo "DIR $d" && ls -la "$d" 2>/dev/null | head -10
done
echo "=== recent files (last 60 min) under /data/vendor /data/log ==="
find /data/vendor /data/log -type f -mmin -60 2>/dev/null | head -30
echo "=== recent files in /data (top level, mmin -60) ==="
find /data -maxdepth 3 -type f -mmin -60 2>/dev/null | grep -v -E 'h7-lab|local/tmp' | head -30
echo "=== pstore ==="
ls -la /sys/fs/pstore 2>/dev/null | head
echo "=== property for bbox ==="
getprop | grep -i bbox | head -10
echo "=== DONE ==="
