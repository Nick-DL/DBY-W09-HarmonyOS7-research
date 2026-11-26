#!/system/bin/sh
F=/cache/h7-bringup/h7-kmsg-ds.txt
echo "=== param logs ==="
for f in param-a.log param-b.log param-samgr.log param-bootevent.log param-completed.log; do
  echo "-- $f"; cat "/cache/h7-bringup/$f" 2>/dev/null
done
echo "=== binder-probe ==="
cat /cache/h7-bringup/binder-probe.log 2>/dev/null
echo "=== ServiceStart/stat2/h7t lines in kmsg ==="
grep -a -E 'ServiceStart|h7t_|stat2|/usr/system/bin' "$F" 2>/dev/null | tail -40
echo "=== H7PROBE markers ==="
grep -a -c 'H7PROBE' "$F" 2>/dev/null
echo "=== probe log file? ==="
ls -l /cache/h7-bringup/probe-*.log 2>/dev/null
echo "=== stat results (preinit-status tail) ==="
tail -40 /cache/h7-bringup/preinit-status.txt 2>/dev/null
