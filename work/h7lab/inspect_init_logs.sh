#!/system/bin/sh
echo "=== UPTIME ==="
cat /proc/uptime
echo "=== KMSG LOG (tail 80) ==="
tail -80 /data/h7-lab/logs/h7-kmsg.log 2>/dev/null
echo "=== INIT OUT (tail 60) ==="
tail -60 /data/h7-lab/logs/h7-init.out 2>/dev/null
echo "=== DMESG REBOOT/WARN TAIL ==="
dmesg 2>/dev/null | grep -iE 'panic|watchdog|reboot|bbox|fault|oops' | tail -20
echo "=== DONE ==="
