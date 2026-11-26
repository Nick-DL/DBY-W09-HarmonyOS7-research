#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
git -C "$K" show HEAD:drivers/huawei_platform/power/hw_kstate/hw_kpwd.c > /tmp/hw_kpwd.c
echo "lines: $(wc -l < /tmp/hw_kpwd.c)"
sed -n '1,140p' /tmp/hw_kpwd.c
echo "====================="
sed -n '140,340p' /tmp/hw_kpwd.c
