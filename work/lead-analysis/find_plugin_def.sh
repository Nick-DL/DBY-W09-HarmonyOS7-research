#!/bin/bash
set -u
V=/var/tmp/w10mnt-vendor
C=/var/tmp/w10mnt-chip_prod
S=/var/tmp/w10mnt-sys_prod
echo "=== vendor/etc/init listing ==="
ls "$V/etc/init" 2>/dev/null | head -60
echo
echo "=== grep '\"plugin\"' in vendor+chip_prod cfg ==="
grep -r -n '"plugin"' "$V/etc/init" "$C/etc/init" 2>/dev/null | head -20
echo
echo "=== grep chipset in vendor/chip_prod etc ==="
grep -r -l -i 'chipset_init\|chipset-init' "$V" "$C" "$S" 2>/dev/null | grep -v selinux | head -20
echo
echo "=== files containing 'lcd_model' (plugin cmds) ==="
grep -r -l 'lcd_model' "$V" "$C" "$S" 2>/dev/null | grep -v selinux | head -10
