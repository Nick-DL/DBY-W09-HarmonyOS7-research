#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== files with power_watchdog ==="
git -C "$K" grep -l 'power_watchdog' HEAD 2>/dev/null | head -10
echo "=== files with hw_shutdown_watchdog ==="
git -C "$K" grep -l 'hw_shutdown_watchdog' HEAD 2>/dev/null | head -10
echo "=== files with msm_stop_pet_wdog ==="
git -C "$K" grep -l 'msm_stop_pet_wdog' HEAD 2>/dev/null | head -10
echo "=== files with hungtask_userlist ==="
git -C "$K" grep -l 'hungtask_userlist' HEAD 2>/dev/null | head -10
echo "=== files with watchdog_v2 ==="
git -C "$K" grep -l 'watchdog_v2' HEAD 2>/dev/null | head -10
