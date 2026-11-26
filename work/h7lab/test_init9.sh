#!/system/bin/sh
H=/data/local/tmp/h7lab
chmod 755 $H
$H down 2>/dev/null
$H killall 2>/dev/null
$H up >/dev/null 2>&1
echo "=== BOOT H7 INIT (bootfail disabled + fake sysrq) ==="
$H init
sleep 15
echo "=== PS ==="
$H ps 2>/dev/null | head -40
echo "=== KMSG TAIL ==="
tail -c 3000 /data/h7-lab/logs/h7-kmsg.log 2>/dev/null | tail -10
echo "=== FAKE SYSRQ SIZE (0 => bootfail never wrote crash) ==="
wc -c /data/h7-lab/logs/null 2>/dev/null
echo "=== ANDROID ==="
getprop sys.boot_completed
cat /proc/uptime
echo "=== DONE ==="
