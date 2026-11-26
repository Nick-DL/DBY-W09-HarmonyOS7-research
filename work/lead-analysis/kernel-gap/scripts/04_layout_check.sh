#!/bin/bash
# Layout check for the kernel-gap audit: donor mounts, dirs, device lists.
set -u
echo '=== donor mounts (non-pseudo) ==='
mount | grep -E 'w10|h7|10sys|10mnt' || true
echo
echo '=== /var/tmp/w10* dirs ==='
ls -d /var/tmp/w10* 2>/dev/null
for d in /var/tmp/w10sys /var/tmp/w10mnt-vendor; do
  [ -d "$d" ] || continue
  echo "--- $d"
  ls "$d" | head -20
  for sub in system vendor chip_prod sys_prod cust data; do
    [ -e "$d/$sub" ] && echo "    [$sub] -> $(ls "$d/$sub" 2>/dev/null | head -5 | tr '\n' ' ')"
  done
done
echo
echo '=== H7 system lib64/bin counts ==='
for d in /var/tmp/w10sys/system/bin /var/tmp/w10sys/system/lib64 /var/tmp/w10sys/system/lib \
         /var/tmp/w10mnt-vendor/bin /var/tmp/w10mnt-vendor/lib64; do
  [ -d "$d" ] && echo "$d : $(find "$d" -maxdepth 1 -type f | wc -l) files, $(du -sh "$d" 2>/dev/null | cut -f1)"
done
echo
echo '=== H7 config files of interest ==='
for f in /var/tmp/w10sys/system/etc/ueventd.config \
         /var/tmp/w10sys/system/etc/init.cfg \
         /var/tmp/w10mnt-vendor/etc/ueventd.config; do
  [ -f "$f" ] && echo "OK $f ($(stat -c%s "$f") bytes)" || echo "missing $f"
done
find /var/tmp/w10sys/system/etc -maxdepth 1 -name 'fstab*' 2>/dev/null
find /var/tmp/w10mnt-vendor/etc -maxdepth 1 -name 'fstab*' 2>/dev/null
echo
echo '=== /var/tmp/h7-abi-audit ==='
ls /var/tmp/h7-abi-audit 2>/dev/null | head -10
echo
echo '=== DBY evidence files ==='
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
ls -la "$ROOT/outputs/baseline-20261107"/{kernel.config,kernel.txt,graphics.txt,hardware.txt,fstab.txt} 2>/dev/null
ls -la "$ROOT/work/current-kallsyms.txt" 2>/dev/null
