#!/bin/bash
set -u
S=/var/tmp/w10sys
echo "=== donor init.cfg: plugin-related lines ==="
grep -n -i 'plugin\|chipset' "$S/system/etc/init.cfg" 2>/dev/null | head -20
echo "=== init.cfg full length ==="
wc -l "$S/system/etc/init.cfg" 2>/dev/null
echo
echo "=== libinit_context strings ==="
strings -a "$S/system/lib64/init/libinit_context.z.so" 2>/dev/null | grep -iE 'chipset|plugin|sub init|subinit|poll sub|timeout' | head -30
echo
echo "=== search all donor cfg trees for chipset_init / plugin ==="
grep -r -l -i 'chipset_init' /var/tmp/w10mnt-vendor/etc/init /var/tmp/w10mnt-chip_prod/etc/init /var/tmp/w10sys/system/etc/init /var/tmp/w10mnt-sys_prod 2>/dev/null | head
grep -r -l '"plugin"' /var/tmp/w10sys/system/etc/init /var/tmp/w10mnt-vendor/etc/init /var/tmp/w10mnt-chip_prod/etc/init 2>/dev/null | head
