#!/bin/bash
set -u
F=/var/tmp/w10sys/system/bin/render_service
ls -l "$F"
echo "=== watchdog/reboot/device strings ==="
strings -a "$F" | grep -a -i -E 'watchdog|power_wd|reboot|hwbootfail|shutdown|mali|kgsl|/dev/' | head -40
echo
echo "=== mali/gpu related ==="
strings -a "$F" | grep -a -i -E 'mali|gpu|kgsl|egl|gl4es' | head -20
echo
echo "=== cfg ==="
grep -r -l 'render_service' /var/tmp/w10sys/system/etc/init/*.cfg 2>/dev/null | head -3
