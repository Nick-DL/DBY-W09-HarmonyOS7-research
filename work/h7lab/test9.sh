#!/system/bin/sh
H=/data/local/tmp/h7lab
$H killall 2>/dev/null
echo "=== SPAWN SAMGR (with param files) ==="
$H spawn samgr /system/bin/samgr 2>/dev/null
sleep 3
echo "=== PS @3s ==="
$H ps 2>/dev/null
sleep 7
echo "=== PS @10s ==="
$H ps 2>/dev/null
echo "=== ANDROID ==="
getprop sys.boot_completed
cat /proc/uptime
echo "=== DONE ==="
