#!/system/bin/sh
H=/data/local/tmp/h7lab
echo "=== KILLALL ==="
$H killall 2>/dev/null
echo "=== SPAWN SAMGR ==="
$H spawn samgr /system/bin/samgr 2>/dev/null
sleep 2
echo "=== PS @2s ==="
$H ps 2>/dev/null
sleep 8
echo "=== PS @10s ==="
$H ps 2>/dev/null
echo "=== DMESG OOPS CHECK ==="
dmesg 2>/dev/null | grep -iE 'ovl_copyattr|bbox|oops|panic|Internal error' | tail -8
echo "=== ANDROID ==="
getprop sys.boot_completed
cat /proc/uptime
echo "=== TAIL SAMGR ==="
$H tail samgr 20 2>/dev/null | grep -v HiLogBase | head -10
echo "=== DONE ==="
