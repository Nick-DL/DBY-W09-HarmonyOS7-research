#!/bin/bash
set -u
V=/var/tmp/w10mnt-vendor/etc/init
for f in hicrypto oeminfo_nvme lcdscreen displayengine; do
  echo "##### $f.cfg"
  cat "$V/$f.cfg" 2>/dev/null
  echo
done
