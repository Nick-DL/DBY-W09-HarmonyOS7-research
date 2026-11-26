#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-src
echo "=== hwbootfail core files ==="
git -C "$K" ls-tree -r --name-only HEAD kernel/hwbootfail/ 2>/dev/null
echo
echo "=== files implementing resume_boot_timer ==="
git -C "$K" grep -l 'resume_boot_timer' HEAD 2>/dev/null
echo
for f in $(git -C "$K" grep -l 'void boot_timer\|boot_timer_handler\|timer_setup' HEAD -- 'kernel/hwbootfail/*' 2>/dev/null | sed 's/^HEAD://'); do
  echo "--- $f"
  git -C "$K" show "HEAD:$f" 2>/dev/null | grep -n -A30 'resume_boot_timer\|boot_timer_handler\|boot_timer_timeout' | head -80
done
