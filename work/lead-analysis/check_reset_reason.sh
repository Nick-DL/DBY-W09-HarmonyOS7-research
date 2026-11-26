#!/system/bin/sh
echo "=== pstore ==="
ls -l /sys/fs/pstore/ 2>/dev/null
echo "=== last reset reason ==="
dmesg 2>/dev/null | grep -iE "reset_reason|reset type|wdog|watchdog|bootfail" | tail -25
echo "=== android boot reason props ==="
getprop ro.boot.reboot_reason 2>/dev/null
getprop ro.boot.bootfailno 2>/dev/null
getprop ro.boot.reset_type 2>/dev/null
cat /proc/cmdline | tr ' ' '\n' | grep -iE "reboot_reason|reset_type|sreason" 2>/dev/null
