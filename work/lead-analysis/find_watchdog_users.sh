#!/system/bin/sh
# Locate binaries that reference the power watchdog device.
set -u
echo "=== watchdogd binaries ==="
ls -l /system/bin/watchdogd /sbin/watchdogd /vendor/bin/watchdogd 2>/dev/null
echo "=== grep power_watchdog / hw_shutdown_watchdog in system binaries (may take a while) ==="
for d in /system/bin /system/lib64 /vendor/bin /vendor/lib64 /system/lib64/hw; do
  [ -d "$d" ] || continue
  grep -a -l -E 'power_watchdog|hw_shutdown_watchdog' "$d"/* 2>/dev/null | head -20
done
echo "=== grep in init/watchdogd specifically ==="
grep -a -o -E '.{0,40}(power_watchdog|hw_shutdown_watchdog).{0,40}' /system/bin/init /system/bin/watchdogd 2>/dev/null | head -10
echo "=== watch dog related files in ramdisk of stock recovery? ==="
ls -l / 2>/dev/null | head -5
