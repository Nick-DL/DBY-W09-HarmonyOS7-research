#!/system/bin/sh
echo "=== UPTIME ==="
cat /proc/uptime
echo "=== BOOT REASON PROPS ==="
getprop ro.boot.bootreason
getprop sys.boot.reason
echo "=== CMDLINE ==="
cat /proc/cmdline
echo "=== DMESG grep panic/watchdog/reboot/fault ==="
dmesg 2>/dev/null | grep -iE 'panic|watchdog|reboot|fault|oops|bbox|s_error' | tail -25
echo "=== KMSG LOG FULL TAIL (last 3000 bytes) ==="
tail -c 3000 /data/h7-lab/logs/h7-kmsg.log 2>/dev/null
echo "=== INIT OUT ==="
tail -30 /data/h7-lab/logs/h7-init.out 2>/dev/null
echo "=== DONE ==="
