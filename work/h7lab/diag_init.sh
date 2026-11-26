#!/system/bin/sh
P=$(cat /data/h7-lab/run/init.pid 2>/dev/null)
echo "=== init pid: $P ==="
cat /proc/$P/status 2>/dev/null | head -8
echo "=== children ==="
ls /proc/$P/task/*/children 2>/dev/null | head
for f in /proc/$P/task/*/children; do echo "$f: $(cat $f 2>/dev/null)"; done | head -10
echo "=== open fds ==="
ls -l /proc/$P/fd 2>/dev/null | head -15
echo "=== wchan/stack ==="
cat /proc/$P/wchan 2>/dev/null; echo
cat /proc/$P/stat 2>/dev/null | cut -d' ' -f1-5
echo "=== zombies anywhere ==="
ps -A 2>/dev/null | awk '$8 ~ /Z/ {print}' | head -10
echo "=== kmsg log freshness ==="
ls -l /data/h7-lab/logs/h7-kmsg.log
echo "=== DONE ==="
