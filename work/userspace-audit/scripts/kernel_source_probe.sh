#!/bin/bash
set -u
K=/var/tmp/matepad11-kernel4-reference
OUT=/var/tmp/h7-abi-audit/kernel-source
mkdir -p "$OUT"
cd "$K" || { echo "NO KERNEL SOURCE at $K"; exit 1; }
echo "=== git describe / version ===" > "$OUT/summary.txt"
git log -1 --format='%H %ci %s' >> "$OUT/summary.txt" 2>&1 || true
grep -E '^(VERSION|PATCHLEVEL|SUBLEVEL|EXTRAVERSION)' Makefile >> "$OUT/summary.txt"
echo "=== dirs with hdf/tokenid/hmfs/hvb in name (depth<=4) ===" >> "$OUT/summary.txt"
find . -maxdepth 4 \( -iname '*hdf*' -o -iname '*tokenid*' -o -iname '*access_token*' -o -iname '*hmfs*' -o -iname '*hvb*' -o -iname '*key_enable*' \) 2>/dev/null | head -100 >> "$OUT/summary.txt"

echo "=== syscall table: fsopen/fspick/move_mount etc in asm-generic/unistd.h ==="
grep -nE '__NR_(open_tree|move_mount|fsopen|fsconfig|fsmount|fspick|pidfd_open|clone3|close_range|openat2|pidfd_getfd|faccessat2|process_madvise|epoll_pwait2|mount_setattr|quotactl_fd|landlock|memfd_secret|process_mrelease|futex_waitv|io_uring|pidfd_send_signal|statx|rseq|memfd_create|userfaultfd|bpf)' include/uapi/asm-generic/unistd.h
echo "=== __NR_syscalls line ==="
grep -n '__NR_syscalls' include/uapi/asm-generic/unistd.h
echo "=== arm64 unistd.h ==="
cat arch/arm64/include/asm/unistd.h | head -60
echo "=== CONFIG entries (arch/arm64/configs + any defconfig) hdf/token/erofs/hmfs/hvb ==="
for f in $(ls arch/arm64/configs/* 2>/dev/null | head -20); do echo "--- $f"; grep -nE 'HDF|TOKEN|ACCESS_|EROFS|HMFS|HVB|BINDER|MEMFD|IO_URING|USERFAULTFD|FANOTIFY|FS_VERITY|FS_ENCRYPTION|PSI|SECCOMP|BPF_SYSCALL' "$f"; done

echo "=== binder.c ioctl list ===" > "$OUT/binder-ioctls.txt"
grep -nE '#define BINDER_(WRITE_READ|SET_CONTEXT_MGR|THREAD_EXIT|SET_MAX_THREADS|VERSION|GET_NODE_DEBUG_INFO|GET_NODE_INFO_FOR_REF|SET_CONTEXT_MGR_EXT|FREEZE|ENABLE_ONEWAY_SPAM_DETECTION|GET_FEATURES|FEATURE_SET)' drivers/android/binder.c include/uapi/linux/android/binder.h 2>/dev/null >> "$OUT/binder-ioctls.txt"
echo "=== binder feature flags in uapi ===" >> "$OUT/binder-ioctls.txt"
grep -nE 'BINDER_FEATURE|feature' include/uapi/linux/android/binder.h 2>/dev/null | head -50 >> "$OUT/binder-ioctls.txt"
echo "=== access token / tokenid kernel side ===" > "$OUT/tokenid.txt"
grep -rln 'ACCESS_TOKENID\|access_token_id\|access_tokenid' --include='*.c' --include='*.h' --include='Kconfig' --include='Makefile' . 2>/dev/null | head -50 >> "$OUT/tokenid.txt"
echo "=== erofs lz4_0padding support ===" > "$OUT/erofs.txt"
grep -rn 'LZ4_0PADDING\|lz4_0padding' fs/erofs/ 2>/dev/null | head -20 >> "$OUT/erofs.txt"
grep -rn 'HUAWEI_EXTENSION\|huawei' fs/erofs/ 2>/dev/null | head -20 >> "$OUT/erofs.txt"
echo "=== config-ish names in Kconfig for hdf/token ===" > "$OUT/kconfig-names.txt"
grep -rn 'config .*\(HDF\|TOKENID\|ACCESS_TOKEN\)' --include='Kconfig*' . 2>/dev/null | head -60 >> "$OUT/kconfig-names.txt"
cat "$OUT/summary.txt"
