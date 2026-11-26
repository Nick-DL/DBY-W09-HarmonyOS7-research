#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== wdog bark/snarl handler source ==="
git -C "$K" grep -n -A30 'static void wdog_bark_irq_handler' HEAD -- '*smb5*' 2>/dev/null | head -60
echo
echo "=== pet the dog / wdog_pet ==="
git -C "$K" grep -n 'pet the dog\|wdog_pet\|WDOG_PET' HEAD -- '*smb5*' '*smb-lib*' 2>/dev/null | head -20
echo
echo "=== bite timeout defines ==="
git -C "$K" grep -n 'BITE_WDOG\|BARK_WDOG\|WDOG_TIMEOUT' HEAD -- '*.h' 2>/dev/null | head -20
