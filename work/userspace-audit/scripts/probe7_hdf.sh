#!/bin/bash
set -u
BASE=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
W=/var/tmp/h7-abi-audit
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
C=$W/mnt-chip_prod
mkdir -p "$C" "$D/evidence/hdf"
if ! mountpoint -q "$C"; then mount -t erofs -o loop,ro "$BASE/chip_prod.img" "$C" 2>/dev/null; fi
echo "=== chip_prod etc/init/hdf_devhost files ==="
ls "$C/etc/init/hdf_devhost" 2>/dev/null | head -80
echo "=== chip_prod etc/hdfconfig ==="
ls -la "$C/etc/hdfconfig" 2>/dev/null
echo "=== pick hdf configs to D ==="
rm -rf "$W/hdfcfg"; mkdir -p "$W/hdfcfg"
cp -a "$C/etc/init/hdf_devhost" "$W/hdfcfg/" 2>/dev/null
cp -a "$C/etc/hdfconfig" "$W/hdfcfg/" 2>/dev/null
cp -a "$C/etc/init/aptouch_daemon.cfg" "$W/hdfcfg/hdf_devhost/" 2>/dev/null
cp -a "$C/etc/display" "$W/hdfcfg/display" 2>/dev/null
cp -a "$C/etc/camera/hdrdisplay/high_display.xml" "$W/hdfcfg/" 2>/dev/null
du -sh "$W/hdfcfg"
tar -C "$W/hdfcfg" -czf "$D/evidence/hdf/chip_prod-hdf-configs.tar.gz" . 2>/dev/null
echo "=== hdf_default.hcb strings (device/driver hints) ==="
strings -n 4 "$C/etc/hdfconfig/hdf_default.hcb" 2>/dev/null | head -120
echo "=== hdf_default.hcb size ==="
ls -la "$C/etc/hdfconfig/hdf_default.hcb" 2>/dev/null
echo "=== hdf devhost cfg sample contents ==="
for f in $(ls "$C/etc/init/hdf_devhost" 2>/dev/null | head -8); do echo "--- $f"; cat "$C/etc/init/hdf_devhost/$f" 2>/dev/null; done
