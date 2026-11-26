#!/system/bin/sh
# Probe reboot_wdt / AP watchdog interfaces on Android.
set -u
echo "=== modules ==="
ls -d /sys/module/*wdt* /sys/module/*watchdog* 2>/dev/null
for m in /sys/module/*wdt*; do
  [ -d "$m" ] || continue
  echo "--- $m"
  ls "$m/parameters" 2>/dev/null
  for f in "$m"/parameters/*; do [ -f "$f" ] && echo "$(basename $f) = $(cat $f 2>/dev/null)"; done
done
echo "=== sysfs/proc nodes ==="
find /sys -iname '*reboot_wdt*' -o -iname '*boot_wdt*' 2>/dev/null | head
ls -l /dev/*wdt* /dev/*watchdog* 2>/dev/null
echo "=== kernel log reboot_wdt ==="
dmesg 2>/dev/null | grep -iE 'reboot_wdt|wdt' | head -20
