#!/system/bin/sh
for f in probe-ds73.log h7-kmsg-ds.txt preinit-status.txt; do
  cp "/cache/h7-bringup/$f" "/data/local/tmp/73_$f" 2>/dev/null
  chmod 644 "/data/local/tmp/73_$f" 2>/dev/null
done
echo "=== probe ==="
cat /data/local/tmp/73_probe-ds73.log 2>/dev/null | head -120
echo "=== ServiceStart lines ==="
grep -a -E 'ServiceStart|h7t_|pathArgs|zz-' /data/local/tmp/73_h7-kmsg-ds.txt 2>/dev/null | tail -30
echo "=== init boot stage lines ==="
grep -a -E 'boot stage|init finish|TriggerServices|Add .* to job' /data/local/tmp/73_h7-kmsg-ds.txt 2>/dev/null | tail -15
