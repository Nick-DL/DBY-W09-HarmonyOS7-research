#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== wdog_bark implementation file ==="
git -C "$K" grep -n 'wdog_bark_irq_handler' HEAD -- 2>/dev/null | head -5
echo
echo "=== files mentioning wdog_bark / WDOG_BARK ==="
git -C "$K" grep -l 'WDOG_BARK\|wdog_bark' HEAD -- 2>/dev/null | head -10
echo
echo "=== charger wdog disable / timer registers ==="
f=$(git -C "$K" grep -l 'wdog_bark_irq_handler' HEAD -- 2>/dev/null | head -1 | sed 's/^HEAD://')
echo "file: $f"
git -C "$K" show "HEAD:$f" 2>/dev/null | grep -n -iE 'wdog|bark|snarl' | head -60
