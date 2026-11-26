#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== grep shutdown_watchdog in kernel tree ==="
git -C "$K" grep -n 'shutdown_watchdog' HEAD -- 2>/dev/null | head -20
echo "=== files under drivers/power/supply/qcom with huawei ==="
git -C "$K" ls-tree -r --name-only HEAD drivers/power/supply/qcom/ 2>/dev/null | grep -i -E 'huawei|charger' | head -20
