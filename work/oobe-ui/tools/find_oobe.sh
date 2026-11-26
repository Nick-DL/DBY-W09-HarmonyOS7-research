#!/bin/bash
set -u
SYS=/var/tmp/w10sys/system
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/oobe-ui/raw
mkdir -p "$OUT"

echo "=== system/app directories (setup/oobe-ish) ==="
ls "$SYS/app" 2>/dev/null | grep -Ei 'setup|provision|oobe|startup|guide|wizard|activation|init|welcome|hmos' | head -40
echo
echo "=== all system/app dirs count and full list (first 200) ==="
ls "$SYS/app" 2>/dev/null | head -200
echo
echo "=== search HAPs by name ==="
find "$SYS/app" -maxdepth 2 -iname '*setup*' -o -maxdepth 2 -iname '*oobe*' -o -maxdepth 2 -iname '*provision*' -o -maxdepth 2 -iname '*startup*' -o -maxdepth 2 -iname '*guide*' -o -maxdepth 2 -iname '*wizard*' 2>/dev/null | head -40
echo
echo "=== other app roots ==="
for d in /var/tmp/w10mnt-sys_prod /var/tmp/w10mnt-vendor /var/tmp/w10mnt-chip_prod; do
  echo "-- $d"
  find "$d" -maxdepth 4 -iname '*setup*' -o -maxdepth 4 -iname '*oobe*' -o -maxdepth 4 -iname '*provision*' -o -maxdepth 4 -iname '*startupguide*' 2>/dev/null | head -20
done
