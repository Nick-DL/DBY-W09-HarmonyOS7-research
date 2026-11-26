#!/bin/bash
# Search local reference trees and the H7 kernel image for the param driver.
set -u
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
echo '=== local refs / anyhmos patches mentioning param device ==='
grep -rIl --include='*.patch' --include='*.c' --include='*.h' --include='*.md' \
  -E '__parameters__|param_ioctl|PARAM_IOCTL|InitParamWorkSpace' "$ROOT/work/refs" 2>/dev/null | head -20
echo
echo '=== H7 boot.img top-level strings probe ==='
BOOT=$ROOT/work/wki-w10/W10-base/boot.img
ls -la "$BOOT" 2>/dev/null
for s in '__parameters__' 'param_ioctl' 'PARAM_IOCTL' 'param_init' 'param_proc' 'InitParamWorkSpace'; do
  printf '%-22s ' "$s"
  grep -c -a -- "$s" "$BOOT" 2>/dev/null || echo 0
done
echo
echo '=== search extracted H7 kernel if unpacked ==='
ls -la /var/tmp/w10rd 2>/dev/null | head
for f in /var/tmp/w10rd/kernel /var/tmp/w10rd/Image* /var/tmp/w10rd/boot/*; do
  [ -f "$f" ] || continue
  echo "--- $f"
  for s in '__parameters__' 'param_ioctl' 'param_init'; do
    printf '  %-20s ' "$s"; grep -c -a -- "$s" "$f" 2>/dev/null || echo 0
  done
done
echo
echo '=== any H7 kernel archive in project ==='
find "$ROOT/work" "$ROOT/outputs" -maxdepth 4 -type f \( -name 'Image*' -o -name 'vmlinux*' -o -name 'kernel' \) 2>/dev/null | head -20
