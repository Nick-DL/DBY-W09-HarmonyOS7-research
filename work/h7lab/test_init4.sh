#!/system/bin/sh
H=/data/local/tmp/h7lab
chmod 755 $H
$H down 2>/dev/null
$H up >/dev/null 2>&1
echo "=== BOOT LOG ==="
tail -10 /data/h7-lab/logs/lab-boot.log 2>/dev/null
echo "=== STUB SIZES IN LAB ==="
$H size /system/lib64/libload_policy.z.so 2>/dev/null
$H size /system/lib64/init/libinit_bootDetector.z.so 2>/dev/null
$H size /system/lib64/platformsdk/libhdi.z.so 2>/dev/null
echo "=== BOOT H7 INIT ==="
$H init
sleep 12
echo "=== PS ==="
$H ps 2>/dev/null | head -30
echo "=== KMSG TAIL ==="
tail -c 5000 /data/h7-lab/logs/h7-kmsg.log 2>/dev/null | tail -12
echo "=== ANDROID ==="
getprop sys.boot_completed
cat /proc/uptime
echo "=== DONE ==="
