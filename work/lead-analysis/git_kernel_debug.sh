#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== git config safe.directory ==="
git config --global --add safe.directory "$K" 2>/dev/null || true
git config --global --add safe.directory '*' 2>/dev/null || true
echo "=== status ==="
git -C "$K" status 2>&1 | head -5
echo "=== rev-parse ==="
git -C "$K" rev-parse HEAD 2>&1 | head -3
echo "=== ls-tree count ==="
git -C "$K" ls-tree -r --name-only HEAD 2>&1 | wc -l
echo "=== ls-tree sample ==="
git -C "$K" ls-tree -r --name-only HEAD 2>&1 | head -10
echo "=== watchdog paths ==="
git -C "$K" ls-tree -r --name-only HEAD 2>&1 | grep -iE 'watchdog|wdt|power_watch' | head -20
