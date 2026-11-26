#!/bin/bash
set -u
W=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/wki-w10/W10-base
for img in vendor chip_prod sys_prod; do
  [ -f "$W/$img.img" ] || { echo "missing $img"; continue; }
  rm -rf "/var/tmp/w10mnt-$img"
  mkdir -p "/var/tmp/w10mnt-$img"
  fsck.erofs --extract="/var/tmp/w10mnt-$img" "$W/$img.img" > "/var/tmp/extract-$img.log" 2>&1 || echo "extract $img failed"
  echo "$img done: $(du -sh /var/tmp/w10mnt-$img 2>/dev/null | cut -f1)"
done
echo ALL_EXTRACTS_DONE
