#!/system/bin/sh
H=/data/local/tmp/h7lab
chmod 755 $H
$H down 2>/dev/null
$H up >/dev/null 2>&1
echo "=== BOOT H7 INIT (fake sysrq) ==="
$H init
sleep 15
echo "=== PS ==="
$H ps 2>/dev/null | head -40
echo "=== KMSG TAIL ==="
tail -c 5000 /data/h7-lab/logs/h7-kmsg.log 2>/dev/null | tail -15
echo "=== INIT OUT ==="
tail -20 /data/h7-lab/logs/h7-init.out 2>/dev/null
echo "=== ANDROID ==="
getprop sys.boot_completed
cat /proc/uptime
echo "=== DONE ==="
