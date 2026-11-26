#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
OUT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-src
echo "=== DBY kernel: hguard files ==="
git -C "$K" grep -l 'hguard' HEAD 2>/dev/null | head -10
echo
echo "=== user_list strings/protocol in hguard ==="
for f in $(git -C "$K" grep -l 'hguard' HEAD -- '*.c' '*.h' 2>/dev/null | sed 's/^HEAD://'); do
  echo "--- $f"
  git -C "$K" show "HEAD:$f" 2>/dev/null | grep -n 'user_list\|on,\|kick\|reset\|reboot\|panic\|proc' | head -30
done
