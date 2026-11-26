#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== hw_kstate dir ==="
git -C "$K" ls-tree -r --name-only HEAD drivers/huawei_platform/power/hw_kstate/ 2>/dev/null
echo
echo "=== hw_kstate files containing watchdog/reset/pet ==="
for f in $(git -C "$K" ls-tree -r --name-only HEAD drivers/huawei_platform/power/hw_kstate/ 2>/dev/null); do
  if git -C "$K" show "HEAD:$f" 2>/dev/null | grep -qiE 'watchdog|hw_wdt|pet|reset'; then
    echo "--- $f"
  fi
done
echo
echo "=== grep watchdog in shutdown_wdt dir ==="
git -C "$K" ls-tree -r --name-only HEAD drivers/shutdown_wdt/ 2>/dev/null
echo
echo "=== kernel/hwbootfail files ==="
git -C "$K" ls-tree -r --name-only HEAD kernel/hwbootfail/ 2>/dev/null | head -20
