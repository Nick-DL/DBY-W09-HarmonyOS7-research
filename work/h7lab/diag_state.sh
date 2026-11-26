#!/system/bin/sh
echo "=== UPTIME ==="
cat /proc/uptime
echo "=== DATE ==="
date
echo "=== LOG FILES ==="
ls -l /data/h7-lab/logs/ 2>/dev/null
echo "=== INIT-LIKE PROCESSES ==="
ps -A 2>/dev/null | grep -E ' init|h7lab' | head -10
echo "=== INIT PID FILE ==="
cat /data/h7-lab/run/init.pid 2>/dev/null
echo "=== KMSG LOG SIZE/TAIL ==="
wc -c /data/h7-lab/logs/h7-kmsg.log 2>/dev/null
tail -c 300 /data/h7-lab/logs/h7-kmsg.log 2>/dev/null
echo
echo "=== DONE ==="
