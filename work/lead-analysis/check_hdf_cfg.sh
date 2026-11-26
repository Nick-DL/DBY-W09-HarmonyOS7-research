#!/bin/bash
S=/var/tmp/w10sys
echo "=== cfg files mentioning hdf_devmgr ==="
grep -rl 'hdf_devmgr' "$S/system/etc/init" 2>/dev/null | head
echo
for f in $(grep -rl 'hdf_devmgr' "$S/system/etc/init" 2>/dev/null | head -3); do
  echo "---- $f"
  grep -n -B3 -A20 'hdf_devmgr' "$f" | head -60
done
echo
echo "=== cfg files mentioning hdf_devhost ==="
grep -rl 'hdf_devhost' "$S/system/etc/init" 2>/dev/null | head -5
for f in $(grep -rl 'hdf_devhost' "$S/system/etc/init" 2>/dev/null | head -2); do
  echo "---- $f"
  grep -n -B4 -A25 'composer_host\|allocator_host' "$f" | head -80
done
