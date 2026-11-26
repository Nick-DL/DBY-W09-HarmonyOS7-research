#!/system/bin/sh
# Inspect kernel watchdog setup visible from Android.
set -u
echo "=== watchdog device nodes ==="
ls -l /dev/watchdog* 2>/dev/null
echo "=== /sys/class/watchdog ==="
ls -l /sys/class/watchdog/ 2>/dev/null
for d in /sys/class/watchdog/*; do
  [ -d "$d" ] || continue
  echo "--- $d"
  cat "$d/identity" 2>/dev/null
  cat "$d/timeout" 2>/dev/null
  cat "$d/state" 2>/dev/null
done
echo "=== pmic charger wdog sysfs ==="
grep -rl "wdog" /sys/class/power_supply/ 2>/dev/null | head
ls /sys/class/power_supply/ 2>/dev/null
echo "=== dmesg wdog ==="
dmesg 2>/dev/null | grep -iE "wdog|watchdog" | head -20
