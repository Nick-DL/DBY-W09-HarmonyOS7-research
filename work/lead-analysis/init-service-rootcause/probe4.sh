#!/bin/bash
set -u
S=/var/tmp/w10sys
echo "=== find cfgs for batterycare/hwnffearly/hdf_devmgr/samgr ==="
grep -rl 'batterycare_service' $S/system/etc/init | head
grep -rl 'hwnffearly' $S/system/etc/init | head
grep -rl 'hdf_devmgr' $S/system/etc/init | head
echo
for f in $(grep -rl 'batterycare_service' $S/system/etc/init | head -1) $(grep -rl 'hwnffearly' $S/system/etc/init | head -1) $(grep -rl 'hdf_devmgr' $S/system/etc/init | head -1); do
  echo "######## $f"; head -80 "$f"; echo
done
echo "=== count services with sandbox field / critical / on-demand ==="
grep -l '"sandbox"' $S/system/etc/init/*.cfg | wc -l
grep -l '"start-mode"' $S/system/etc/init/*.cfg | wc -l
grep -h '"sandbox"' $S/system/etc/init/*.cfg | head -10
echo
echo "=== batterycare cfg raw fields ==="
grep -rl 'batterycare' $S/system/etc/init | head -3
