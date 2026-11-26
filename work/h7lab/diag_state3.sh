#!/system/bin/sh
echo "=== BINARY VERSION CHECK ==="
ls -l /data/local/tmp/h7lab
strings /data/local/tmp/h7lab 2>/dev/null | grep -c 'seeded files (manifest)'
echo "=== LAB STATUS ==="
/data/local/tmp/h7lab status 2>/dev/null
echo "=== LAB PS ==="
/data/local/tmp/h7lab ps 2>/dev/null | head -40
echo "=== ALL H7-ISH PROCESSES ==="
ps -A 2>/dev/null | grep -E 'init|samgr|hdf|render|hilog|param' | head -20
echo "=== KMSG LOG mtime/size ==="
ls -l /data/h7-lab/logs/h7-kmsg.log 2>/dev/null
echo "=== KMSG TAIL (last 1500 bytes) ==="
tail -c 1500 /data/h7-lab/logs/h7-kmsg.log 2>/dev/null
echo
echo "=== FAKE SYSRQ CONTENT ==="
od -An -c /data/h7-lab/logs/null 2>/dev/null
echo "=== UPTIME ==="
cat /proc/uptime
echo "=== DONE ==="
