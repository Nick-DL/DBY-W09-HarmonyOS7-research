#!/system/bin/sh
H=/data/local/tmp/h7lab
chmod 755 $H
$H down 2>/dev/null
$H up 2>&1 | tail -6
echo "=== BOOT H7 INIT ==="
$H init
echo "=== WAIT 10s ==="
sleep 10
echo "=== PS ==="
$H ps 2>/dev/null | head -25
echo "=== PS COUNT ==="
$H ps 2>/dev/null | wc -l
echo "=== KMSG TAIL ==="
tail -c 5000 /data/h7-lab/logs/h7-kmsg.log 2>/dev/null | tail -12
echo "=== ANDROID ==="
getprop sys.boot_completed
cat /proc/uptime
echo "=== DONE ==="
