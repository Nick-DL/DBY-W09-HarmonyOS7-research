#!/bin/bash
set -u
S=/var/tmp/w10sys
echo "=== cfgs defining watchdog_service ==="
grep -r -l 'watchdog_service' "$S/system/etc/init" /var/tmp/w10mnt-vendor/etc/init /var/tmp/w10mnt-chip_prod/etc/init 2>/dev/null | head
echo
echo "=== matching lines ==="
grep -r -n 'watchdog_service' "$S/system/etc/init" 2>/dev/null | head -10
echo
echo "=== service def context ==="
f=$(grep -r -l 'watchdog_service' "$S/system/etc/init" 2>/dev/null | head -1)
echo "file: $f"
grep -n -A12 '"name" : "watchdog_service"' "$f" 2>/dev/null | head -20
echo
echo "=== who starts it (start commands) ==="
grep -r -n 'start watchdog_service' "$S/system/etc/init" /var/tmp/w10mnt-vendor/etc/init /var/tmp/w10mnt-chip_prod/etc/init 2>/dev/null | head
