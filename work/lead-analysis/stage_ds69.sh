#!/system/bin/sh
for f in param-samgr.log param-completed.log param-bootevent.log h7-kmsg-ds.txt; do
  cp "/cache/h7-bringup/$f" "/data/local/tmp/69_$f" 2>/dev/null
  chmod 644 "/data/local/tmp/69_$f" 2>/dev/null
done
echo "=== param logs ==="
for f in param-samgr.log param-completed.log param-bootevent.log; do echo "-- $f"; cat "/data/local/tmp/69_$f" 2>/dev/null; done
echo "=== ServiceStart lines ==="
grep -a 'ServiceStart' /data/local/tmp/69_h7-kmsg-ds.txt 2>/dev/null | tail -20
