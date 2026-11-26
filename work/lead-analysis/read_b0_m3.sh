#!/system/bin/sh
echo "=== b0-runner.log (strings) ==="
strings /cache/h7-bringup/b0-runner.log 2>/dev/null | head -60
echo "=== b0-status ==="
cat /cache/h7-bringup/b0-status.txt 2>/dev/null | strings | head -20
echo "=== kmsg last 40 lines (raw-ish) ==="
tail -c 8000 /cache/h7-bringup/h7-kmsg-ds.txt 2>/dev/null | strings | tail -45
echo "=== bootfail / panic mentions ==="
strings /cache/h7-bringup/h7-kmsg-ds.txt 2>/dev/null | grep -a -i -E 'bootfail|panic|crash|abort' | tail -25
