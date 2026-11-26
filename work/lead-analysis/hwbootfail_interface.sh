#!/bin/bash
set -u
K=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dby4-kernel-reference
echo "=== hwbootfail ioctl/device definitions ==="
git -C "$K" grep -n '_IO\|ioctl\|proc_create\|misc_register\|device_create\|unlocked_ioctl' HEAD -- 'kernel/hwbootfail/*' 2>/dev/null | head -40
echo
echo "=== bootfail_qcom.c: how reboot is triggered ==="
git -C "$K" show HEAD:kernel/hwbootfail/chipsets/qcom/bootfail_qcom.c 2>/dev/null | grep -n 'reboot\|reset\|panic\|timer\|work\|stage' | head -40
echo
echo "=== adapter_qcom qcom_reboot context ==="
git -C "$K" show HEAD:kernel/hwbootfail/chipsets/qcom/adapter_qcom.c 2>/dev/null | sed -n '340,410p'
