#!/bin/bash
set -u
A=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit/elf/system/lib64/init
ls -l "$A" 2>/dev/null
echo "=== grep kickdog/InitWatchdog in plugin libs ==="
for f in "$A"/*.so; do
  if strings -a "$f" 2>/dev/null | grep -qiE 'kickdog|InitWatchdog|OpenInitWatchdog'; then
    echo "--- $f"
    strings -a "$f" 2>/dev/null | grep -iE 'kickdog|InitWatchdog|OpenInitWatchdog|watchdog' | head -20
  fi
done
