#!/bin/bash
# Assess CONFIG_HMFS_FS and the tmpfs/dev requirements of the H7 param workspace.
set -u
SRC=/var/tmp/matepad11-kernel4-h7src
REF=/var/tmp/matepad11-kernel4-reference
CFG=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/kernel.config
echo '=== fs/hmfs Kconfig ==='
cat "$SRC/fs/hmfs/Kconfig" 2>/dev/null || cat "$REF/fs/hmfs/Kconfig"
echo
echo '=== fs/hmfs Makefile ==='
head -30 "$SRC/fs/hmfs/Makefile" 2>/dev/null
echo
echo '=== fs/Makefile hmfs hook ==='
grep -n 'hmfs' "$SRC/fs/Makefile" 2>/dev/null
echo
echo '=== fs/hmfs source inventory ==='
find "$SRC/fs/hmfs" -name '*.c' -o -name '*.h' | head -60
echo "c files: $(find "$SRC/fs/hmfs" -name '*.c' | wc -l), total lines: $(cat $(find "$SRC/fs/hmfs" -name '*.c') 2>/dev/null | wc -l)"
echo
echo '=== external dependencies of fs/hmfs ==='
grep -rhoE '#include <[a-z0-9_/.-]+>' "$SRC/fs/hmfs" 2>/dev/null | sort -u | head -40
echo
echo '=== device config: fs/param-relevant symbols ==='
grep -E '^(CONFIG_(TMPFS|SHMEM|HMFS|F2FS_FS|EXT4_FS|FS_ENCRYPTION|SECURITY_SELINUX|SELINUX|SECCOMP|SECCOMP_FILTER|KEYS|USERFAULTFD|FANOTIFY|DEVTMPFS|ANDROID_BINDERFS|MODULES|BLK_DEV_LOOP))\b' "$CFG" | head -40
echo
echo '=== existing hmfs in any DBY config / defconfig ==='
grep -rn 'HMFS' "$SRC/fs/Kconfig" "$SRC/fs/hmfs/Kconfig" "$SRC/arch/arm64/configs" 2>/dev/null | head -10
