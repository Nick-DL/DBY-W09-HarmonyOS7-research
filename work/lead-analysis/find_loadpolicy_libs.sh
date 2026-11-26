#!/bin/bash
set -u
echo "=== find libload_policy / libselinux in donor trees ==="
find /var/tmp/w10sys /var/tmp/w10mnt-vendor /var/tmp/w10mnt-chip_prod /var/tmp/w10mnt-sys_prod -name 'libload_policy*' -o -name 'libselinux*.so*' -o -name 'librestorecon*' 2>/dev/null | head -20
echo
echo "=== system/lib64/init listing (donor) ==="
ls /var/tmp/w10sys/system/lib64/init/ 2>/dev/null | head -40
