#!/bin/bash
set -u
S=/var/tmp/w10sys
echo "=== files in extracted system referencing chipset_init ==="
grep -r -a -l 'chipset_init' "$S" 2>/dev/null | head -20
echo
echo "=== files referencing lcd_host or /sys/class/graphics/fb0 ==="
grep -r -a -l 'lcd_host' "$S" 2>/dev/null | head -20
echo
echo "=== system/etc/init dir ==="
ls "$S/system/etc/init" 2>/dev/null | head -40
