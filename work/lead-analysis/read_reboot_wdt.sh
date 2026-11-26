#!/bin/bash
set -u
F=/var/tmp/matepad11-kernel4-reference/drivers/staging/android/hwlogger/hw_reboot_wdt.c
wc -l "$F"
echo "=== key interface lines ==="
grep -n -E 'proc|misc|device_create|DEVICE_ATTR|reboot|timeout|write|open|sysfs' "$F" | head -50
echo
echo "=== first 180 lines ==="
sed -n '1,180p' "$F"
