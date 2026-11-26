#!/bin/bash
set -u
echo "=== cfg files containing sandbox key (donor trees) ==="
for root in /var/tmp/w10sys /var/tmp/w10mnt-vendor /var/tmp/w10mnt-chip_prod /var/tmp/w10mnt-sys_prod; do
  [ -d "$root" ] || continue
  grep -r -l '"sandbox"' "$root"/etc/init* "$root"/etc/*.cfg 2>/dev/null
  grep -r -l '"sandbox"' "$root"/etc/init 2>/dev/null
done | sort -u | head -40
echo
echo "=== count of cfg files per tree ==="
for root in /var/tmp/w10sys /var/tmp/w10mnt-vendor /var/tmp/w10mnt-chip_prod /var/tmp/w10mnt-sys_prod; do
  [ -d "$root" ] || continue
  echo "$root: $(find "$root"/etc/init -name '*.cfg' 2>/dev/null | wc -l) cfg in etc/init"
done
echo
echo "=== /system/etc/init cfg files (core services) ==="
ls /var/tmp/w10sys/system/etc/init/ 2>/dev/null | head -40
echo
echo "=== sample: cfg with chipset sandbox (first match) ==="
f=$(grep -r -l '"sandbox"' /var/tmp/w10mnt-chip_prod/etc /var/tmp/w10mnt-vendor/etc 2>/dev/null | head -1); echo "file: $f"; head -60 "$f" 2>/dev/null
