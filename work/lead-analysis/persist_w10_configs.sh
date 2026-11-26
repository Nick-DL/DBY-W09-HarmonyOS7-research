#!/bin/bash
set -eu
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/w10-configs
mkdir -p "$D"
cp -a /var/tmp/w10mnt-vendor/etc/init "$D/vendor-etc-init" 2>/dev/null || true
cp -a /var/tmp/w10mnt-chip_prod/etc/init "$D/chip_prod-etc-init" 2>/dev/null || true
mkdir -p "$D/autorun"
cp -a /var/tmp/w10sys/system/lib64/init/autorun/*.so "$D/autorun/" 2>/dev/null || true
cp -a /var/tmp/w10sys/system/etc/init.cfg "$D/init.cfg" 2>/dev/null || true
cp -a /var/tmp/w10sys/system/etc/init "$D/system-etc-init" 2>/dev/null || true
echo "copied:"; du -sh "$D"; ls "$D"
