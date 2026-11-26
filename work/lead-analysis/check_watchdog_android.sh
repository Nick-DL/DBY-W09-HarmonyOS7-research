#!/system/bin/sh
echo "=== watchdog nodes ==="
ls -l /dev/power_watchdog /dev/hw_shutdown_watchdog /dev/watchdog /dev/watchdog0 2>&1
echo "=== /proc/misc ==="
cat /proc/misc 2>/dev/null
echo "=== /sys/class/watchdog ==="
ls -l /sys/class/watchdog 2>/dev/null
echo "=== pm8150b wdog sysfs ==="
ls /sys/class/power_supply/ 2>/dev/null
find /sys -name '*wdog*' -maxdepth 4 2>/dev/null | head -20
