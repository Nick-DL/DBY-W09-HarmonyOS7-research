#!/system/bin/sh
getprop sys.boot_completed
getprop ro.boot.bootreason
cat /proc/cmdline | tr ' ' '\n' | grep -E 'reboot_reason|reset_type|bootfailno|enter_recovery'
echo === dmesg tail ===
dmesg | tail -40
