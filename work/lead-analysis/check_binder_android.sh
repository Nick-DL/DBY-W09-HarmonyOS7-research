#!/system/bin/sh
echo "=== android binder nodes ==="
ls -l /dev/binder* 2>/dev/null
ls -l /dev/binderfs 2>/dev/null
cat /proc/misc 2>/dev/null | grep -i binder
cat /sys/class/misc/binder/dev 2>/dev/null
echo "=== hwboot / boot_detector services in donor system cfgs (device side copy) ==="
ls /system/etc/init/ 2>/dev/null | grep -iE "boot|hwboot" | head
