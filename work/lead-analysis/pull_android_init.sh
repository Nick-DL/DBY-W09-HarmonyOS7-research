#!/system/bin/sh
# Pull Android init binary and charger sysfs listing for watchdog RE.
set -u
ls -l /system/bin/init /init 2>/dev/null
cp /system/bin/init /data/local/tmp/android-init.bin 2>/dev/null && echo "copied init"
ls -l /data/local/tmp/android-init.bin
echo "=== power_supply files ==="
for d in /sys/class/power_supply/*; do
  echo "--- $d"
  ls "$d" 2>/dev/null | tr '\n' ' '
  echo
done
echo "=== any wdog sysfs ==="
find /sys -name '*wdog*' -o -name '*watchdog*' 2>/dev/null | head -20
