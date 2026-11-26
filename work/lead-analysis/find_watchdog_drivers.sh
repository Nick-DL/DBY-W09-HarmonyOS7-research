#!/bin/bash
set -u
K=/var/tmp/matepad11-kernel4-reference
echo "=== watchdog-related source files ==="
find "$K" -name '*watchdog*' -o -name '*kpwd*' -o -name '*shutdown_wdt*' 2>/dev/null | head -20
echo
echo "=== hw_kpwd / power_watchdog / shutdown_wdt strings in source ==="
grep -rl 'hw_kpwd\|power_watchdog\|hw_shutdown_watchdog' "$K" 2>/dev/null | head -10
echo
echo "=== sysfs attrs of power watchdog ==="
for f in $(grep -rl 'hw_kpwd\|power_watchdog' "$K" 2>/dev/null | head -5); do
  echo "---- $f"
  grep -n 'DEVICE_ATTR\|module_param\|sysfs\|enable\|disable\|timeout' "$f" | head -20
done
echo
echo "=== reboot_wdt ==="
grep -rl 'reboot_wdt' "$K" 2>/dev/null | head -5
echo
echo "=== bootfail / hguard ==="
grep -rl 'hguard' "$K" 2>/dev/null | head -5
