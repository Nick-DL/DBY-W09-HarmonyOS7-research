#!/bin/bash
set -u
W=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
which erofsfuse dump.erofs 2>/dev/null
mkdir -p /var/tmp/w10mnt
for img in system vendor chip_prod sys_prod; do
  if [ -f "$W/$img.img" ]; then
    if ! mountpoint -q "/var/tmp/w10mnt/$img" 2>/dev/null; then
      mkdir -p "/var/tmp/w10mnt/$img"
      erofsfuse "$W/$img.img" "/var/tmp/w10mnt/$img" 2>/dev/null && echo "mounted $img" || echo "mount $img failed"
    fi
  fi
done
ls /var/tmp/w10mnt 2>/dev/null
echo "=== grep kickdog in mounted images ==="
grep -r -a -l 'kickdog' /var/tmp/w10mnt 2>/dev/null | head -10
echo "=== grep OpenInitWatchdogFile ==="
grep -r -a -l 'OpenInitWatchdogFile' /var/tmp/w10mnt 2>/dev/null | head -10
