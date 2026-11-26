#!/system/bin/sh
for f in param-test.log param-completed.log param-bootevent.log h7-kmsg-ds.txt; do
  cp "/cache/h7-bringup/$f" "/data/local/tmp/70_$f" 2>/dev/null
  chmod 644 "/data/local/tmp/70_$f" 2>/dev/null
done
echo "=== param-test ==="
cat /data/local/tmp/70_param-test.log 2>/dev/null
echo "=== ServiceStart lines (all) ==="
grep -a 'ServiceStart\|h7test\|IsServiceInvalid' /data/local/tmp/70_h7-kmsg-ds.txt 2>/dev/null | tail -25
