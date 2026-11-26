#!/bin/bash
set -u
K=/var/tmp/matepad11-kernel4-reference
C=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/kernel.config
echo "=== ACCESS_TOKENID feature/ioctl constants ==="
grep -rn 'ACCESS_TOKENID_FEATURE_VALUE\|ACCESS_TOKEN_ID_IOCTL_BASE\|ACCESS_TOKENID_MAX_NR' "$K/include" "$K/drivers/accesstokenid" 2>/dev/null
echo
echo "=== binder.c context around line 160 ==="
sed -n '150,170p' "$K/drivers/android/binder.c"
echo
echo "=== blackbox config + device names ==="
grep -n 'BLACKBOX\|bbox' "$C" | head -20
grep -rn 'config .*BLACKBOX' "$K" --include='Kconfig*' 2>/dev/null | head
grep -rn 'misc_register\|\.name\s*=\|device_create\|"bbox' "$K/drivers/blackbox/blackbox_core.c" 2>/dev/null | head -20
echo
echo "=== metacrypt search (case-insens) ==="
grep -rli 'metacrypt' "$K" --include='*.c' --include='*.h' --include='Kconfig*' 2>/dev/null | head -10
echo
echo "=== ION / dmabuf heaps in running config ==="
grep -nE '^CONFIG_(ION|ION_|DMABUF|DMA_SHARED_BUFFER|ANDROID_ION)' "$C" | head -20
echo
echo "=== HDF in running config / source (any case) ==="
grep -inE 'hdf' "$C" | head -10
grep -rli 'hdf_devmgr\|hdf_kevent\|hdf_core' "$K/drivers" "$K/fs" --include='*.c' --include='*.h' 2>/dev/null | head -10
echo
echo "=== HVB / verified boot in source ==="
grep -rli 'verifiedboot\|verified_boot\|hwverified\|hvb' "$K/drivers" "$K/fs" "$K/security" --include='*.c' --include='*.h' 2>/dev/null | grep -v 'meson\|pv88080\|sis\|qxl' | head -10
echo
echo "=== cgroup controller list compile (Workingset) ==="
grep -n 'HW_CGROUP_WORKINGSET\|CONFIG_CGROUP_WORKINGSET' "$C" | head
echo
echo "=== zram hyperhold config ==="
grep -n 'HYPERHOLD' "$C" | head -10
echo
echo "=== /proc/pressure, PSI ==="
grep -n 'CONFIG_PSI' "$C" | head -5
echo
echo "=== fsverity / fscrypt / f2fs encrypt ==="
grep -nE '^CONFIG_(FS_VERITY|FS_ENCRYPTION|F2FS_FS_ENCRYPTION)' "$C" | head -10
echo
echo "=== selinux policy version max in source (confirmed) and H7 policy.31 file ==="
grep -n 'POLICYDB_VERSION_MAX' "$K/security/selinux/include/security.h"
echo
echo "=== key_enable / hks / hvcrypto driver names in source ==="
grep -rli 'key_enable\|hks_client\|hvcrypto' "$K/drivers" "$K/security" --include='*.c' --include='*.h' 2>/dev/null | head -10
