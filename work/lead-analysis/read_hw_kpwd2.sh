#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== hw_kpwd.c tail ==="
sed -n '340,431p' /tmp/hw_kpwd.c
echo
echo "=== callers of msm_stop_pet_wdog / pet_stop ==="
git -C "$K" grep -n 'msm_stop_pet_wdog\|pet_stop\|stop_pet' HEAD -- 2>/dev/null | head -30
echo
echo "=== watchdog.h symbols ==="
git -C "$K" show HEAD:include/soc/qcom/watchdog.h 2>/dev/null | head -60
