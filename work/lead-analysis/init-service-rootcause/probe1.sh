#!/bin/bash
set -u
echo "=== /var/tmp mounts ==="
mount | grep -E 'w10|erofs' | head -20
ls -ld /var/tmp/w10sys /var/tmp/w10mnt-vendor /var/tmp/w10mnt-chip_prod /var/tmp/w10mnt-sys_prod 2>&1
echo
echo "=== locate init cfgs ==="
for base in /var/tmp/w10sys /var/tmp/w10sys/usr /var/tmp/w10sys/system; do
  if [ -d "$base/etc/init" ]; then echo "INITCFG DIR: $base/etc/init"; ls "$base/etc/init" | head -20; fi
done
echo
echo "=== samgr-related cfg files ==="
find /var/tmp/w10sys -maxdepth 4 -name '*samgr*' -o -maxdepth 4 -name 'sa_main*' 2>/dev/null | head -20
echo
echo "=== find any file named *.cfg mentioning samgr (first 20) ==="
grep -rl 'samgr' /var/tmp/w10sys/etc/init /var/tmp/w10sys/system/etc/init 2>/dev/null | head -20
echo
echo "=== sandbox / seccomp / passwd ==="
for p in /var/tmp/w10sys/etc/sandbox /var/tmp/w10sys/system/etc/sandbox /var/tmp/w10sys/etc/seccomp /var/tmp/w10sys/system/etc/seccomp /var/tmp/w10sys/etc/passwd /var/tmp/w10sys/system/etc/passwd /var/tmp/w10sys/etc/group /var/tmp/w10sys/system/etc/group; do
  if [ -e "$p" ]; then echo "EXIST $p"; ls -la "$p" 2>/dev/null | head -12; else echo "MISS  $p"; fi
done
echo
echo "=== sa_main / samgr binaries & profile ==="
ls -la /var/tmp/w10sys/system/bin/sa_main /var/tmp/w10sys/system/bin/samgr 2>&1
ls -la /var/tmp/w10sys/system/profile/samgr.json 2>&1
echo
echo "=== system/etc listing (root level) ==="
ls /var/tmp/w10sys/etc 2>/dev/null | head -60
