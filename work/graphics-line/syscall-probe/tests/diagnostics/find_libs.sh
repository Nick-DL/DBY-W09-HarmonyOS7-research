#!/bin/bash
set -u
for d in /var/tmp/w10sys /var/tmp/w10mnt-vendor /var/tmp/w10mnt-chip_prod /var/tmp/w10mnt-sys_prod; do
  echo "== $d"
  find "$d" \( -name 'libffrt.so' -o -name 'libsync_fence.z.so' \) 2>/dev/null | head -4
done
echo
echo "== libs in system/lib64 matching ffrt/sync_fence =="
ls /var/tmp/w10sys/system/lib64 2>/dev/null | grep -iE 'ffrt|sync_fence' | head
ls /var/tmp/w10sys/system/lib64/chipset-sdk-sp 2>/dev/null | grep -iE 'ffrt|sync_fence' | head
