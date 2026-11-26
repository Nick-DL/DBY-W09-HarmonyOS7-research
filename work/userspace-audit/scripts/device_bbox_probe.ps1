$ErrorActionPreference = 'Continue'
$adb = 'D:\Program Files\platform-tools\adb.exe'
function Run($label, $cmd) {
    Write-Output "===== $label ====="
    $out = & $adb shell $cmd 2>&1
    $out | ForEach-Object { $_ }
    Write-Output ""
}
Run "device state" "getprop sys.boot_completed; cat /proc/sys/kernel/random/boot_id"
Run "bbox sysfs/dev" "ls -la /sys/devices/virtual/bbox 2>&1; ls -la /sys/devices/virtual/bbox/bbox 2>&1; cat /sys/devices/virtual/bbox/bbox/dev 2>&1"
Run "bbox dev nodes" "ls -la /dev/bbox* 2>&1; ls /dev | grep -iE 'bbox|hguard|poweroff' 2>&1"
Run "poweroff reason" "cat /proc/poweroff_reason 2>&1; ls -la /proc/poweroff_reason 2>&1"
Run "hguard" "ls -la /proc/sys/hguard 2>&1; cat /proc/sys/hguard/user_list 2>&1"
Run "cmdline" "cat /proc/cmdline 2>&1"
Run "misc bcb" "ls -la /dev/block/by-name/misc 2>&1"
Run "hw reboot watchdog proc" "ls -la /proc/reboot_watchdog 2>&1"
Run "dev kmsg watch" "ls -la /dev/kmsg 2>&1"
