#!/bin/bash
set -u
for K in /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby-kernel-reference; do
  echo "===== $K"
  git -C "$K" log --oneline -1 2>/dev/null
  git -C "$K" rev-parse --abbrev-ref HEAD 2>/dev/null
  echo "--- watchdog-related files:"
  git -C "$K" ls-tree -r --name-only HEAD 2>/dev/null | grep -iE 'watchdog|wdt' | head -20
done
