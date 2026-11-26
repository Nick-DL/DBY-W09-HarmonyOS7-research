#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
git -C "$K" show HEAD:drivers/power/supply/qcom/qpnp-smb5.c > /tmp/qpnp-smb5.c
echo "=== wdog handlers ==="
grep -n -A30 'static void wdog_bark_irq_handler' /tmp/qpnp-smb5.c
grep -n -A25 'static void wdog_snarl_irq_handler' /tmp/qpnp-smb5.c
echo
echo "=== wdog config / disable in smb5-lib ==="
git -C "$K" show HEAD:drivers/power/supply/qcom/smb5-lib.c > /tmp/smb5-lib.c
grep -n -i 'wdog\|wd_' /tmp/smb5-lib.c | head -40
