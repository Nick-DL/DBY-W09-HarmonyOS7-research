#!/system/bin/sh
echo "=== current android cmdline reboot reason ==="
cat /proc/cmdline | tr ' ' '\n' | grep -iE 'reboot|reset|sreason|reason'
echo "=== dmesg first lines ==="
dmesg 2>/dev/null | head -5
echo "=== dmesg main_reason / boot reason ==="
dmesg 2>/dev/null | grep -iE 'main_reason|reboot_reason|reset_reason|boot_reason|poweroff' | head -10
echo "=== property ro.boot ==="
getprop | grep -iE 'reboot|reset|boot.reason' | head -10
