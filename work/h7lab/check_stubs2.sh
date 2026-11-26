#!/system/bin/sh
H=/data/local/tmp/h7lab
chmod 755 $H
echo "=== LAB BOOT LOG TAIL ==="
tail -25 /data/h7-lab/logs/lab-boot.log 2>/dev/null
echo "=== STUB PRESENCE (toybox ls) ==="
$H exec /system/bin/toybox ls -l /system/lib64/libload_policy.z.so /system/lib64/init/libinit_bootDetector.z.so /system/lib64/reboot_trap.so 2>/dev/null
echo "=== STUB CONTENT SIZE ==="
$H exec /system/bin/toybox cat /system/lib64/libload_policy.z.so 2>/dev/null | wc -c
echo "=== DONE ==="
