#!/bin/bash
set -u
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
echo "=== init.cfg (first 150 lines) ==="
head -150 "$A/elf/system/etc/init.cfg" 2>/dev/null
echo
echo "=== init.cfg plugins section ==="
grep -n -A20 '"plugins"' "$A/elf/system/etc/init.cfg" 2>/dev/null | head -40
echo
echo "=== watchdog_service strings ==="
strings -a "$A/elf/system/bin/watchdog_service" 2>/dev/null | grep -iE 'watchdog|/dev/|hdf|timeout|reset|reboot|param' | head -40
