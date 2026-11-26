#!/system/bin/sh
for f in param-test.log param-bootevent.log param-completed.log h7-kmsg-ds.txt preinit-status.txt; do
  cp "/cache/h7-bringup/$f" "/data/local/tmp/71_$f" 2>/dev/null
  chmod 644 "/data/local/tmp/71_$f" 2>/dev/null
done
echo "=== param-test ==="; cat /data/local/tmp/71_param-test.log 2>/dev/null
echo "=== ServiceStart / h7test lines ==="
grep -a -E 'ServiceStart|h7test|IsServiceInvalid' /data/local/tmp/71_h7-kmsg-ds.txt 2>/dev/null | tail -30
echo "=== stat results in status ==="
grep -a -E '^(stat|selinux|binder)' /data/local/tmp/71_preinit-status.txt 2>/dev/null | tail -20
