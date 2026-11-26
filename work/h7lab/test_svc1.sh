#!/system/bin/sh
H=/data/local/tmp/h7lab
chmod 755 $H
$H down 2>/dev/null
$H killall 2>/dev/null
$H up >/dev/null 2>&1
echo "=== BOOT H7 INIT ==="
$H init
sleep 4
echo "=== PS after init ==="
$H ps 2>/dev/null | head -10
echo "=== SPAWN SAMGR (param service now available from init) ==="
$H spawn samgr /system/bin/samgr 2>/dev/null
sleep 3
echo "=== PS @3s ==="
$H ps 2>/dev/null | head -15
sleep 4
echo "=== PS @7s ==="
$H ps 2>/dev/null | head -15
echo "=== TAIL SAMGR (filtered) ==="
$H tail samgr 500 2>/dev/null | grep -v HiLogBase | tail -15
echo "=== SPAWN HDF ==="
$H spawn hdf /system/bin/hdf_devmgr 2>/dev/null
sleep 2
echo "=== PS FINAL ==="
$H ps 2>/dev/null | head -20
echo "=== ANDROID ==="
getprop sys.boot_completed
cat /proc/uptime
echo "=== DONE ==="
