#!/bin/bash
# Locate the bootfail timer mechanism and disable switches.
set -u
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
echo "=== files matching boot_detector ==="
find "$A" -iname '*boot*detector*' -o -iname '*bootfail*' 2>/dev/null | head -20
echo
echo "=== grep bootfail in all extracted configs ==="
grep -rl 'bootfail\|BootFail\|boot_fail' "$A/evidence" 2>/dev/null | head -20
echo
echo "=== boot_detector.cfg content ==="
find "$A" -iname 'boot_detector.cfg' -exec cat {} \; 2>/dev/null | head -150
echo
echo "=== init binary strings with bootfail ==="
INIT=/var/tmp/w10rd/system/bin/init
strings -a "$INIT" 2>/dev/null | grep -iE 'bootfail|boot_fail|faildetect|timerctrl' | head -60
