#!/bin/bash
# Cross-check the DBY running kernel config/symbols for the interfaces H7 needs,
# and inspect the current preinit workarounds (read-only).
set -u
ROOT=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
CFG=$ROOT/outputs/baseline-20261107/kernel.config
K=$ROOT/work/current-kallsyms.txt
SRC=/var/tmp/matepad11-kernel4-reference
BI=$ROOT/work/boot-image/h7
OUT=$ROOT/work/lead-analysis/kernel-gap/data
LOG=$OUT/dby-config-crosscheck.txt
{
echo "=== DBY running kernel config: candidate gap symbols ==="
for s in CONFIG_PSI CONFIG_CGROUP_PIDS CONFIG_CGROUP_DEVICE CONFIG_CGROUP_CPUACCT CONFIG_CGROUP_FREEZER \
         CONFIG_MEMCG CONFIG_CPUSETS CONFIG_BLK_CGROUP CONFIG_CGROUP_BPF CONFIG_FAIR_GROUP_SCHED \
         CONFIG_RT_GROUP_SCHED CONFIG_WATCHDOG CONFIG_WATCHDOG_CORE CONFIG_QCOM_WATCHDOG_V2 \
         CONFIG_PSTORE CONFIG_PSTORE_RAM CONFIG_PSTORE_PMSG CONFIG_FUSE_FS CONFIG_CUSE \
         CONFIG_ASHMEM CONFIG_ION CONFIG_DMABUF_HEAPS CONFIG_DMA_SHARED_BUFFER \
         CONFIG_HID_UHID CONFIG_INPUT_UINPUT CONFIG_USERFAULTFD CONFIG_BPF_SYSCALL \
         CONFIG_MEMFD_CREATE CONFIG_SECCOMP_FILTER CONFIG_KEYS CONFIG_FS_ENCRYPTION \
         CONFIG_F2FS_FS CONFIG_EXT4_FS CONFIG_EROFS_FS CONFIG_HMFS_FS CONFIG_OVERLAY_FS \
         CONFIG_DM_VERITY CONFIG_ZRAM CONFIG_ZSMALLOC CONFIG_CONFIGFS_FS CONFIG_FUNCTIONFS \
         CONFIG_ANDROID_BINDERFS CONFIG_ANDROID_BINDER_IPC CONFIG_ACCESS_TOKENID \
         CONFIG_SECURITY_SELINUX CONFIG_SECURITYFS CONFIG_DEVTMPFS CONFIG_TMPFS \
         CONFIG_PID_NS CONFIG_USER_NS CONFIG_NET_NS CONFIG_IPC_NS CONFIG_UTS_NS \
         CONFIG_ARM64_SW_TTBR0_PAN CONFIG_ARM64_PAN CONFIG_ARM64_UAO; do
  line=$(grep -m1 -E "^${s}=" "$CFG" 2>/dev/null)
  [ -n "$line" ] || line=$(grep -m1 -E "^# ${s} is not set" "$CFG" 2>/dev/null)
  printf '%-42s %s\n' "$s" "${line:-ABSENT}"
done
echo
echo "=== SELinux policy version ceiling in DBY 4.19 source ==="
grep -rn 'POLICYDB_VERSION_MAX\|POLICYDB_VERSION_BOUNDARY\|POLICYDB_VERSION_29\|POLICYDB_VERSION_30\|POLICYDB_VERSION_31' "$SRC/security/selinux/include/security.h" 2>/dev/null | head -10
echo
echo "=== key symbols: PSI / cgroup pids / ashmem / dma_heap / fuse / pstore ==="
for pat in 'psi_' 'cgroup_pids' 'task_counter' 'ashmem' 'dma_heap' 'fuse_dev' 'pstore' 'zram'; do
  n=$(grep -cE "$pat" "$K" 2>/dev/null || true)
  echo "--- /$pat/ -> $n"; grep -E "$pat" "$K" 2>/dev/null | awk '{print $3}' | head -6 | tr '\n' ' '; echo
done
echo
echo "=== current preinit workarounds: device nodes it creates/opens (h7_preinit_v63.c) ==="
grep -nE '"/(dev|sys|proc)[^"]*"' "$BI/h7_preinit_v63.c" 2>/dev/null | head -80
echo
echo "=== preinit mknod / mount / chmod calls ==="
grep -nE 'mknod|mount\(|symlink|mkdir' "$BI/h7_preinit_v63.c" 2>/dev/null | head -60
} > "$LOG" 2>&1
tr -d '\000' < "$LOG" > "${LOG%.txt}-clean.txt"
echo "written $LOG"
