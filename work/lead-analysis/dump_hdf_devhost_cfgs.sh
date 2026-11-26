#!/bin/bash
set -u
C=/var/tmp/w10mnt-chip_prod/etc/init/hdf_devhost
echo "=== files ==="
ls -l "$C" 2>/dev/null
echo
echo "=== all commands in all cfg files (write/exec/mkdir/mount/wait...) ==="
for f in "$C"/*.cfg; do
  echo "##### $(basename $f)"
  grep -oE '"[a-z_]+[^"]*"' "$f" 2>/dev/null | sed 's/^"//; s/"$//' | grep -vE '^\{$' | head -120
done
