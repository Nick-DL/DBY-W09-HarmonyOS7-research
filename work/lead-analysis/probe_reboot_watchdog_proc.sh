#!/system/bin/sh
# Inspect /proc/reboot_watchdog and find userspace users.
set -u
echo "=== /proc/reboot_watchdog ==="
ls -l /proc/reboot_watchdog 2>/dev/null
cat /proc/reboot_watchdog 2>/dev/null | head -20
echo "=== grep reboot_watchdog in binaries ==="
for d in /system/bin /system/lib64 /vendor/bin /vendor/lib64; do
  [ -d "$d" ] || continue
  grep -a -l 'reboot_watchdog' "$d"/* 2>/dev/null | head -10
done
echo "=== watchdogd strings ==="
strings -a /system/bin/watchdogd 2>/dev/null | head -40
