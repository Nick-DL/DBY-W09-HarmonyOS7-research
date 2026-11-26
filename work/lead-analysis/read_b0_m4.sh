#!/system/bin/sh
echo "=== b0-status ==="
cat /cache/h7-bringup/b0-status.txt 2>/dev/null | strings
echo "=== b0-samgr.log ==="
strings /cache/h7-bringup/b0-samgr.log 2>/dev/null | head -10
echo "=== b0-runner.log tail ==="
strings /cache/h7-bringup/b0-runner.log 2>/dev/null | tail -25
echo "=== preinit-status devrefresh/stat lines ==="
grep -a -E 'devrefresh|vdi_' /cache/h7-bringup/preinit-status.txt 2>/dev/null | tail -10
echo "=== samgr alive in proc at end? (snap tail) ==="
strings /cache/h7-bringup/h7-snap-ds.txt 2>/dev/null | grep -a -E 'comm=samgr|PID1 WCHAN' | tail -5
