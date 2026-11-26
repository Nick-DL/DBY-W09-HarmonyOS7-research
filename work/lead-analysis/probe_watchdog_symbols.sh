#!/system/bin/sh
echo "=== kallsyms: power_watchdog / shutdown ==="
grep -i -E "power_watchdog|shutdown_watchdog|pw_wdt|power_wd" /proc/kallsyms 2>/dev/null | head -30
echo "=== dmesg watchdog init ==="
dmesg 2>/dev/null | grep -i -E "power_watchdog|shutdown_watchdog|watchdog_v2|hw_wdt|wdt" | head -30
echo "=== all modules ==="
ls /sys/module 2>/dev/null | sort | head -100
