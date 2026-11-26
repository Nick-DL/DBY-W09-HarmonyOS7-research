#!/bin/bash
set -u
S=/var/tmp/w10sys
echo "=== cfgs mentioning hwboot / boot_detector / bootevent ==="
grep -r -l -iE 'hwboot|boot_detector|bootevent\.' "$S/system/etc/init" 2>/dev/null | head -20
echo
echo "=== matching lines ==="
grep -r -n -iE 'hwboot|boot_detector|bootevent\.' "$S/system/etc/init" 2>/dev/null | head -40
echo
echo "=== hw boot binaries present? ==="
ls -l "$S/system/bin/hwboot_time" "$S/system/bin/boot_detector" 2>/dev/null
ls "$S/system/bin" 2>/dev/null | grep -iE 'hwboot|bootfail|bootdetect' | head
