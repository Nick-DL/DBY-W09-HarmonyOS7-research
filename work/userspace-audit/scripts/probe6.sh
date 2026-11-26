#!/bin/bash
set -u
E=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
L=$E/evidence/listings
K=/var/tmp/matepad11-kernel4-reference
C=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/kernel.config
echo "=== selinux entries in system listing ==="
grep -i 'selinux' "$L/system-full.txt" | head -60
echo "=== selinux entries in vendor listing ==="
grep -i 'selinux' "$L/vendor-full.txt" | head -30
echo "=== selinux entries in sys_prod/chip_prod ==="
grep -i 'selinux' "$L/sys_prod-full.txt" "$L/chip_prod-full.txt" | head -20
echo "=== policy entries anywhere ==="
grep -i 'policy' "$L"/*.txt | grep -iv 'policy_service\|policy_manager\|policy.json\|policy_definition' | head -40
echo
echo "=== running config HMFS (case-insens) ==="
grep -in 'hmfs' "$C" || echo "(no HMFS option in running config)"
echo "=== merge_kona_defconfig HMFS ==="
grep -in 'hmfs' "$K/arch/arm64/configs/merge_kona_defconfig" || echo "(not in merge_kona_defconfig)"
echo "=== normalized config HMFS ==="
grep -in 'hmfs' /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/source4-normalized.config || echo "(no hmfs in source4-normalized)"
echo
echo "=== binder.h ioctl + feature region 280-340 ==="
sed -n '280,340p' "$K/include/uapi/linux/android/binder.h"
echo "=== binder.c feature set + access token handler ==="
sed -n '6225,6290p' "$K/drivers/android/binder.c"
echo "=== binder near feature_set struct usage ==="
grep -n 'binder_feature_set\|feature_set\|BINDER_GET_TOKEN\|access_token' "$K/drivers/android/binder.c" | head -20
