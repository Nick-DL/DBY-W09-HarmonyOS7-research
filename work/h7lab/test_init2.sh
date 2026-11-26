#!/system/bin/sh
H=/data/local/tmp/h7lab
chmod 755 $H
$H down 2>/dev/null
$H up 2>&1 | tail -5
echo "=== BOOT H7 INIT ==="
$H init
sleep 10
echo "=== PS @10s ==="
$H ps 2>/dev/null | head -20
echo "=== PROCESS COUNT IN LAB ==="
$H ps 2>/dev/null | wc -l
echo "=== KMSG TAIL ==="
tail -c 6000 /data/h7-lab/logs/h7-kmsg.log 2>/dev/null | tail -15
echo "=== INIT OUT ==="
tail -20 /data/h7-lab/logs/h7-init.out 2>/dev/null
echo "=== ANDROID ==="
getprop sys.boot_completed
cat /proc/uptime
echo "=== SAMGR CHECK (Android ps) ==="
ps -A 2>/dev/null | grep -E 'samgr|init' | head -10
echo "=== DONE ==="
