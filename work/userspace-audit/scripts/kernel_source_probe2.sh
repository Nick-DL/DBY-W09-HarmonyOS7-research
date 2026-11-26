#!/bin/bash
set -u
K=/var/tmp/matepad11-kernel4-reference
echo "=== unistd.h from 700 to end ==="
sed -n '700,760p' "$K/include/uapi/asm-generic/unistd.h"
echo "=== all __NR defines >= 400 ==="
grep -nE '#define __NR_[a-z0-9_]+ (4[0-9][0-9])' "$K/include/uapi/asm-generic/unistd.h"
echo "=== POLICYDB max version ==="
grep -n 'POLICYDB_VERSION_MAX\|POLICYDB_VERSION_' "$K/security/selinux/include/security.h" | tail -15
echo "=== HMFS kconfig/config ==="
grep -rn 'HMFS' "$K/fs/Kconfig" "$K/fs/Makefile" 2>/dev/null | head
grep -n 'HMFS' "$K/fs/hmfs/Kconfig" 2>/dev/null | head
ls "$K/fs/hmfs" | head -20
grep -n 'HMFS' "$K/arch/arm64/configs/merge_kona_defconfig" 2>/dev/null
echo "=== running config HMFS/io_uring/userfaultfd/fanotify/hvb/key_enable ==="
grep -nE 'HMFS|IO_URING|USERFAULTFD|FANOTIFY|HVB|KEY_ENABLE|LOCKDOWN|INTEGRITY|SECURITY_SELINUX_POLICYDB|HDF' /mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/kernel.config | head -40
echo "=== binder freeze/oneway/feature in kernel ==="
grep -nE 'BINDER_FREEZE|BINDER_ENABLE_ONEWAY_SPAM|BINDER_FEATURE|binder_feature' "$K/drivers/android/binder.c" "$K/include/uapi/linux/android/binder.h" 2>/dev/null | head -30
echo "=== hdf mentions in kernel tree ==="
grep -rli 'hdf' "$K/drivers" --include='*.c' --include='*.h' --include='Kconfig*' --include='Makefile' 2>/dev/null | head -20
echo "=== key_enable mentions ==="
grep -rn 'key_enable' "$K/drivers" "$K/security" 2>/dev/null | head -20
echo "=== hvb mentions ==="
grep -rli 'hvb' "$K/drivers" "$K/fs" "$K/security" --include='*.c' --include='*.h' --include='Kconfig*' 2>/dev/null | head -20
echo "=== access_tokenid.c head ==="
head -80 "$K/drivers/accesstokenid/access_tokenid.c"
echo "=== access token binder hooks ==="
grep -n 'tokenid\|access_token' "$K/drivers/android/binder.c" | head -20
echo "=== proc base tokenid ==="
grep -n 'tokenid\|access_token' "$K/fs/proc/base.c" | head
