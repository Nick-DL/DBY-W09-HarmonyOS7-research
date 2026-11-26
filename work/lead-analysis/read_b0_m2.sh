#!/system/bin/sh
echo "=== b0-runner.log ==="
cat /cache/h7-bringup/b0-runner.log 2>/dev/null
echo "=== b0-status.txt ==="
cat /cache/h7-bringup/b0-status.txt 2>/dev/null
echo "=== b0 per-service logs ==="
for f in b0-samgr.log b0-hdf_devmgr.log b0-composer_host.log b0-allocator_host.log; do
  echo "-- $f"; head -c 600 "/cache/h7-bringup/$f" 2>/dev/null; echo
done
echo "=== kmsg tail (last 25 lines) ==="
tail -c 6000 /cache/h7-bringup/h7-kmsg-ds.txt 2>/dev/null | tr -c '[:print:]\n' ' ' | tail -30
echo
echo "=== panic/oops/abnormal in kmsg ==="
grep -a -i -E 'panic|Oops|watchdog|reboot|Fatal|Exception' /cache/h7-bringup/h7-kmsg-ds.txt 2>/dev/null | tail -20
