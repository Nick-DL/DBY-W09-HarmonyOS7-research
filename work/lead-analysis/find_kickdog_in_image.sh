#!/bin/bash
set -u
W=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
echo "=== disk space ==="
df -h /mnt/d /var/tmp | tail -3
echo "=== erofs tools help (extract) ==="
fsck.erofs --help 2>&1 | head -20
echo
echo "=== grep kickdog in system.img (may take ~1min) ==="
grep -a -b -o -m3 'kickdog_init' "$W/system.img" 2>/dev/null | head -3
echo "=== grep OpenInitWatchdogFile in system.img ==="
grep -a -b -o -m3 'OpenInitWatchdogFile' "$W/system.img" 2>/dev/null | head -3
