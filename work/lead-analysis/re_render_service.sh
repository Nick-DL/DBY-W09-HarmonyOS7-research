#!/bin/bash
set -u
SYS=/var/tmp/w10sys
VEN=/var/tmp/w10mnt-vendor
echo "=== locate librender_service* ==="
find "$SYS" "$VEN" -name 'librender_service*' -o -name 'librender_service_base*' 2>/dev/null | head
echo
for f in $(find "$SYS" "$VEN" -name 'librender_service*.so' 2>/dev/null | head -3); do
  echo "######## $f"
  echo "-- NEEDED:"
  llvm-readelf -d "$f" 2>/dev/null | grep NEEDED | head -25
  echo "-- watchdog/reboot/device strings:"
  strings -a "$f" | grep -a -i -E 'watchdog|hw_shutdown|power_watchdog|reboot|/dev/|mali|kgsl|egl' | head -30
  echo
done
