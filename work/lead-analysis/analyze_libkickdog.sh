#!/bin/bash
set -u
S=/var/tmp/w10sys/system/lib64/init/autorun
echo "=== autorun plugins ==="
ls -l "$S" 2>/dev/null
echo
echo "=== libkickdog strings ==="
strings -a "$S/libkickdog.z.so" 2>/dev/null | head -80
echo
echo "=== paths / protocol strings ==="
strings -a "$S/libkickdog.z.so" 2>/dev/null | grep -E '^/|on,|kick|watchdog|Watchdog|init_watchdog' | head -40
