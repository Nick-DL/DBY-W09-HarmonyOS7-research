#!/bin/bash
set -u
for base in /var/tmp/w10mnt-vendor /var/tmp/w10mnt-chip_prod /var/tmp/w10mnt-sys_prod /var/tmp/w10sys; do
  echo "##### $base"
  grep -r -l 'hicrypto_server' "$base" 2>/dev/null | head -10
  echo "-- oeminfo_nvme_server:"
  grep -r -l 'oeminfo_nvme_server' "$base" 2>/dev/null | head -6
done
echo
echo "=== detail: cfg files with hicrypto_server ==="
f=$(grep -r -l 'hicrypto_server' /var/tmp/w10sys /var/tmp/w10mnt-vendor /var/tmp/w10mnt-chip_prod /var/tmp/w10mnt-sys_prod 2>/dev/null | head -1)
echo "first: $f"
[ -n "$f" ] && cat "$f" | head -80
