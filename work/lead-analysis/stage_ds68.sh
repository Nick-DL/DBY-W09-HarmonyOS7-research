#!/system/bin/sh
for f in param-bootevent.log param-completed.log h7-kmsg-ds.txt h7-snap-ds.txt; do
  cp "/cache/h7-bringup/$f" "/data/local/tmp/68_$f" 2>/dev/null
  chmod 644 "/data/local/tmp/68_$f" 2>/dev/null
done
echo "=== param logs ==="
cat /data/local/tmp/68_param-bootevent.log 2>/dev/null
echo "---"
cat /data/local/tmp/68_param-completed.log 2>/dev/null
echo "=== SAMGR count ==="
grep -a -c SAMGR /data/local/tmp/68_h7-kmsg-ds.txt 2>/dev/null
echo "=== ServiceStart count ==="
grep -a -c ServiceStart /data/local/tmp/68_h7-kmsg-ds.txt 2>/dev/null
ls -l /data/local/tmp/68_*
