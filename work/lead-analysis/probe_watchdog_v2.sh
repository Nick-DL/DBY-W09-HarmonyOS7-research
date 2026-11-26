#!/system/bin/sh
echo "=== watchdog_v2 module ==="
ls /sys/module/watchdog_v2/ 2>/dev/null
echo "-- parameters"
ls /sys/module/watchdog_v2/parameters 2>/dev/null
for f in /sys/module/watchdog_v2/parameters/*; do [ -e "$f" ] && echo "$f = $(cat $f 2>/dev/null)"; done
echo "-- holders"
cat /sys/module/watchdog_v2/holders/* 2>/dev/null
echo "=== misc dev info ==="
cat /sys/class/misc/power_watchdog/dev 2>/dev/null
cat /sys/class/misc/hw_shutdown_watchdog/dev 2>/dev/null
echo "=== kallsyms from watchdog_v2 (if module) ==="
grep -i "watchdog_v2\|hw_shutdown" /proc/kallsyms 2>/dev/null | head -20
