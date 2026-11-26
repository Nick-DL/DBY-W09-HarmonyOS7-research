#!/system/bin/sh
echo "=== UPTIME ==="
cat /proc/uptime
echo "=== DATE ==="
date
echo "=== LOG FILES ==="
ls -l /data/h7-lab/logs/ 2>/dev/null
echo "=== FAKE SYSRQ FILE (size/content) ==="
wc -c /data/h7-lab/logs/null 2>/dev/null
cat /data/h7-lab/logs/null 2>/dev/null | head -c 64 | od -An -c | head -3
echo "=== INIT PID + PROCESSES ==="
cat /data/h7-lab/run/init.pid 2>/dev/null
ps -A 2>/dev/null | grep -E ' init|h7lab' | head -10
echo "=== KMSG LOG TAIL ==="
wc -c /data/h7-lab/logs/h7-kmsg.log 2>/dev/null
tail -c 1200 /data/h7-lab/logs/h7-kmsg.log 2>/dev/null
echo
echo "=== NEWEST BBOX ==="
ls -lt /data/log/bbox 2>/dev/null | head -4
echo "=== DONE ==="
