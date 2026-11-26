#!/bin/bash
set -u
S=/var/tmp/w10sys
echo "=== init.reboot.cfg ==="
cat "$S/system/etc/init/init.reboot.cfg"
echo
echo "=== cfgs referencing stopAllServices ==="
grep -rln 'stopAllServices' "$S/system/etc/init"
echo "=== cfgs referencing bootevent.boot.completed ==="
grep -rln 'bootevent.boot.completed' "$S/system/etc/init"
echo
echo "=== list cfg files count ==="
ls "$S/system/etc/init" | wc -l
echo "=== init.cfg first 120 lines ==="
sed -n '1,120p' "$S/system/etc/init.cfg"
