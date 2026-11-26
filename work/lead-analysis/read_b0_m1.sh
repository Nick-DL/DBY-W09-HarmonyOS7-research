#!/system/bin/sh
for f in b0-runner.log b0-samgr.log b0-status.txt; do
  echo "===== $f ====="
  cat "/cache/h7-bringup/$f" 2>/dev/null
  echo
done
echo "===== probe files ====="
ls -l /cache/h7-bringup/probe-*.log 2>/dev/null
echo "===== samgr mentions in kmsg ====="
grep -a -E 'B0RUN|samgr|SAMGR' /cache/h7-bringup/h7-kmsg-ds.txt 2>/dev/null | tail -25
