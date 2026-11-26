#!/system/bin/sh
echo "=== processes holding power_watchdog / hw_shutdown_watchdog ==="
for p in /proc/[0-9]*; do
  pid=${p#/proc/}
  ls -l "$p/fd" 2>/dev/null | grep -E "power_watchdog|hw_shutdown_watchdog" >/dev/null 2>&1 && {
    echo "pid $pid ($(cat $p/comm 2>/dev/null))"
    ls -l "$p/fd" 2>/dev/null | grep -E "power_watchdog|hw_shutdown_watchdog"
  }
done
echo "=== watchdog sysfs/debugfs ==="
find /sys /proc -maxdepth 4 \( -iname '*power*watchdog*' -o -iname '*shutdown*watchdog*' \) 2>/dev/null | head -20
ls /sys/kernel/debug 2>/dev/null | grep -i -E "wdg|watchdog|power" | head
echo "=== dmesg power_watchdog lines ==="
dmesg 2>/dev/null | grep -i -E "power_wdog|power_watchdog|shutdown_watchdog" | head -10
echo "=== kptr_restrict ==="
cat /proc/sys/kernel/kptr_restrict 2>/dev/null
