#!/system/bin/sh
echo "=== misc class watchdog entries ==="
ls -l /sys/class/misc/ 2>/dev/null | grep -i -E "watchdog|wdt|power_wd|hw_shutdown"
for d in /sys/class/misc/*watchdog* /sys/class/misc/*wdt*; do
  [ -e "$d" ] || continue
  echo "-- $d"
  ls "$d" 2>/dev/null | head -20
done
echo "=== modules of interest ==="
ls /sys/module 2>/dev/null | grep -i -E "watchdog|wdt|huawei|hw_|charger|power_wd"
echo "=== kallsyms watchdog symbols ==="
grep -i -E "watchdog|wdog" /proc/kallsyms 2>/dev/null | head -40
