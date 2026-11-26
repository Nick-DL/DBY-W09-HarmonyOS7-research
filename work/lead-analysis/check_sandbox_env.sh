#!/bin/bash
set -u
for d in /var/tmp/w10mnt-vendor /var/tmp/w10mnt-chip_prod /var/tmp/w10mnt-sys_prod; do
  echo "== $d/etc sandbox configs"
  find "$d/etc" -maxdepth 3 -name '*sandbox*' 2>/dev/null | head -10
done
echo "== donor system sandbox configs"
ls /var/tmp/w10sys/system/etc/sandbox/ 2>/dev/null
echo "== mksandbox binary"
ls -l /var/tmp/w10sys/system/bin/mksandbox /var/tmp/w10sys/vendor/bin/mksandbox 2>/dev/null
find /var/tmp/w10sys /var/tmp/w10mnt-vendor /var/tmp/w10mnt-chip_prod -name 'mksandbox' 2>/dev/null | head
echo "== cfg referencing mksandbox"
grep -r -l 'mksandbox' /var/tmp/w10sys/system/etc/init/ 2>/dev/null | head
echo "== sandbox json example keys"
head -c 600 /var/tmp/w10sys/system/etc/sandbox/system-sandbox.json 2>/dev/null
echo
echo "== init strings: how service enters sandbox (sandbox value 0/1?) =="
strings -a /var/tmp/w10sys/system/bin/sanboxhelper 2>/dev/null | head -1
