$ErrorActionPreference = 'Continue'
$adb = 'D:\Program Files\platform-tools\adb.exe'
function Run($label, $cmd) {
    Write-Output "===== $label ====="
    $out = & $adb shell $cmd 2>&1
    if ($LASTEXITCODE -ne 0) { Write-Output "[exit $LASTEXITCODE]" }
    $out | ForEach-Object { $_ }
    Write-Output ""
}
Run "ps hdf/ohos" "ps -A -o PID,NAME 2>/dev/null | grep -iE 'hdf|devhost|devmgr|samgr|render_service|composer|foundation|hilogd|appspawn'"
Run "dev hdf" "ls -la /dev/hdf 2>&1; ls -la /dev | grep -iE 'hdf|dma|bbox|xpm|encaps|access|ion|kgsl|dri|input_mt|ts_aft|hvgr|mali|code_sign|boot_partition'"
Run "df and mounts of interest" "mount | grep -E 'erofs|f2fs|binder|cgroup|configfs|pstore|debugfs' | head -40"
Run "sys hdf/hvb/metacrypt" "ls /sys/kernel 2>/dev/null; ls /sys/devices/virtual 2>/dev/null | head -40"
Run "hyperhold/devfreq" "ls /sys/kernel/hyperhold 2>&1 | head; ls /sys/class/devfreq 2>&1 | head"
Run "selinux policy path" "ls -la /vendor/etc/selinux/prebuild_sepolicy 2>/dev/null; ls /system/etc/selinux 2>/dev/null"
Run "modules" "cat /proc/modules 2>/dev/null | head -20; ls /vendor/lib/modules 2>/dev/null | head"
Run "keyrings" "cat /proc/keys 2>/dev/null | head -5; ls /proc/sys/kernel/keys 2>/dev/null"
Run "hdf proc" "ls /proc/devhost 2>/dev/null; cat /proc/devhost/root 2>/dev/null | head -5; ls /dev/unix/socket 2>/dev/null | head"
