$ErrorActionPreference = 'Continue'
$adb = 'D:\Program Files\platform-tools\adb.exe'
function Run($label, $cmd) {
    Write-Output "===== $label ====="
    $out = & $adb shell $cmd 2>&1
    if ($LASTEXITCODE -ne 0) { Write-Output "[exit $LASTEXITCODE]" }
    $out | ForEach-Object { $_ }
    Write-Output ""
}
Run "uname" "uname -a; echo; cat /proc/version"
Run "filesystems" "cat /proc/filesystems"
Run "selinux" "cat /sys/fs/selinux/policyvers 2>/dev/null; cat /sys/fs/selinux/enforce 2>/dev/null; getenforce 2>/dev/null"
Run "key devices" "for d in /dev/access_token_id /dev/bbox /dev/bboxdevice /dev/dma_heap /dev/dma_reclaim /dev/dri /dev/kgsl-3d0 /dev/ion /dev/input /dev/binder /dev/hvgr0 /dev/xpm /dev/memcg /dev/frz /dev/workingset /dev/pids /dev/encaps /dev/unix /dev/snd /dev/graphics /dev/fb0 /dev/tty; do if [ -e `$d ]; then echo \"EXIST `$d\"; else echo \"MISS  `$d\"; fi; done"
Run "hyperhold/metacrypt sysfs" "for d in /sys/kernel/hyperhold /sys/kernel/metacrypt /sys/kernel/hungtask /sys/kernel/metacrypt/status /sys/kernel/mm/workingset /sys/block/zram0 /sys/kernel/debug; do if [ -e `$d ]; then echo \"EXIST `$d\"; else echo \"MISS  `$d\"; fi; done"
Run "dev dma_heap/dri content" "ls -la /dev/dma_heap 2>/dev/null; ls -la /dev/dri 2>/dev/null; ls -la /dev/input 2>/dev/null | head -20"
Run "binder/misc" "ls -la /dev/binder* /dev/hwbinder /dev/vndbinder /dev/access_token_id /dev/bbox* 2>&1 | head -20"
Run "kallsyms check" "grep -E 'access_tokenid|access_token_id|blackbox|dma_heap|dma_buf|hdf|hyperhold|metacrypt|workingset|dm_verity|zram' /proc/kallsyms | head -40"
Run "binder syscalls present" "grep -E ' (__arm64_sys_pidfd_open|__arm64_sys_pidfd_send_signal|__arm64_sys_fsopen|__arm64_sys_clone3|__arm64_sys_openat2|__arm64_sys_close_range|__arm64_sys_faccessat2|__arm64_sys_io_uring_setup)$' /proc/kallsyms"
Run "cgroup mounts" "cat /proc/mounts | grep -E 'cgroup|pstore|configfs|erofs|f2fs|selinux|binder|debugfs|tracefs' "
Run "zram" "cat /sys/block/zram0/disksize 2>/dev/null; cat /sys/block/zram0/comp_algorithm 2>/dev/null; ls /sys/block/zram0/ 2>/dev/null | head -20"
Run "config.gz" "ls -la /proc/config.gz 2>/dev/null; zcat /proc/config.gz 2>/dev/null | grep -E 'CONFIG_(HMFS|HYPERHOLD|ACCESS_TOKENID|BLACKBOX|ION|DMABUF|EROFS|FS_VERITY|FS_ENCRYPTION|ANDROID_BINDER|IO_URING|USERFAULTFD|FANOTIFY|PSI|SECCOMP|CGROUP_FREEZER|MEMCG|HW_CGROUP_WORKINGSET)_?[A-Z]*=' | head -40"
Run "kernel cmdline" "cat /proc/cmdline"
Run "boot state" "getprop sys.boot_completed; getprop ro.build.version.harmony; getprop ro.build.display.id"
