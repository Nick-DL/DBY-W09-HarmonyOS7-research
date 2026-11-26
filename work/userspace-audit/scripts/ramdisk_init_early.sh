#!/bin/bash
set -u
W=/var/tmp/h7-abi-audit
D=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/userspace-audit
R=$W/ramdisk/root
mkdir -p "$D/elf/ramdisk/bin" "$D/elf/ramdisk/lib"
cp -f "$R/bin/init_early" "$D/elf/ramdisk/bin/init_early" 2>/dev/null
cp -f "$R/lib/ld-musl-aarch64.so.1" "$D/elf/ramdisk/lib/ld-musl-aarch64.so.1" 2>/dev/null
cp -f "$R/lib64/libload_policy.z.so" "$D/elf/ramdisk/lib64_libload_policy.z.so" 2>/dev/null
echo "=== ramdisk root dirs ==="
find "$R" -maxdepth 1 -mindepth 1 -printf '%y %p\n' | sort
echo "=== init_early info ==="
file "$D/elf/ramdisk/bin/init_early"
readelf -h "$D/elf/ramdisk/bin/init_early" | head -12
readelf -d "$D/elf/ramdisk/bin/init_early" | grep -E 'NEEDED|INTERP' | sed 's/^ *//'
echo "=== init_early strings: mount/fs/dev/kernel interfaces ==="
strings -a -n 5 "$D/elf/ramdisk/bin/init_early" | grep -iE '/dev/|/proc/|/sys/|mount|switch_root|pivot|erofs|f2fs|ext4|dm-verity|verity|hvb|fstab|binder|access_token|dma_heap|hmfs|loop|uevent|selinux|seccomp|reboot|watchdog|/usr|/system' | sort -u | head -150
echo "=== scan init_early + ramdisk libc syscalls ==="
python3 "$D/scripts/scan_syscalls.py" \
  "$D/elf/ramdisk/bin/init_early" \
  "$D/elf/ramdisk/lib/ld-musl-aarch64.so.1" \
  "$D/elf/ramdisk/lib64_libload_policy.z.so" \
  > "$D/evidence/syscall-summary-ramdisk.txt" 2>&1
tail -40 "$D/evidence/syscall-summary-ramdisk.txt"
echo "=== running config selected options dump ==="
C=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/outputs/baseline-20261107/kernel.config
grep -E '^CONFIG_(MODULES|MODULE_UNLOAD|KEYS|CONFIGFS_FS|PSTORE|CGROUPS|CGROUP_FREEZER|MEMCG|HW_CGROUP_WORKINGSET|ZRAM|ZRAM_DEDUP|PSI|SECCOMP|SECCOMP_FILTER|BPF_SYSCALL|ION|DMA_SHARED_BUFFER|ANDROID_BINDER_IPC|ANDROID_BINDERFS|BINDER_TRANSACTION_PROC_BRIEF|ACCESS_TOKENID|BLACKBOX|FS_ENCRYPTION|FS_ENCRYPTION_INLINE_CRYPT|F2FS_FS_ENCRYPTION|FS_VERITY|FS_VERITY_BUILTIN_SIGNATURES|EROFS_FS|EROFS_FS_ZIP|EROFS_FS_HUAWEI_EXTENSION|DM_VERITY|DM_VERITY_AVB|SELINUX|SECURITY_SELINUX|BLK_DEV_LOOP|OVERLAY_FS|FUSE_FS|INCREMENTAL_FS|CGROUP_PIDS|CGROUP_BPF|CGROUP_SCHED|SCHED_WALT|DEVFREQ|THERMAL|INPUT_EVDEV|INPUT_MT|DRM|DRM_MSM|FB|QCOM_KGSL|ZSMALLOC|ZSWAP|UNIX|NET|INET|PACKET|SECURITY|CRYPTO_AES|CRYPTO_XTS|CRYPTO_CTS|USER_NS|PID_NS|NET_NS|IPC_NS|UTS_NS|CGROUP_NS|MEMFD_CREATE|STATX|ARCH_MMAP_RND_BITS|HARDENED_USERCOPY|PANIC_ON_REFCOUNT_ERROR)' "$C" | head -100
