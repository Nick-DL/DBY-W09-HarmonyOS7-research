#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== grep ipi_en ==="
git -C "$K" grep -n 'ipi_en' HEAD -- 2>/dev/null | head -20
echo "=== grep watchdog_v2 ==="
git -C "$K" grep -n 'watchdog_v2' HEAD -- 2>/dev/null | head -20
echo "=== files under drivers/huawei (top) ==="
git -C "$K" ls-tree -d HEAD drivers/ 2>/dev/null | head
git -C "$K" ls-tree -r --name-only HEAD drivers/ 2>/dev/null | grep -i -E 'huawei|watchdog' | head -40
