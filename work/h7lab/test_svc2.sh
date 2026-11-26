#!/system/bin/sh
H=/data/local/tmp/h7lab
echo "=== CURRENT PS ==="
$H ps 2>/dev/null | head -20
echo "=== SPAWN HILOGD ==="
$H spawn hilogd /system/bin/hilogd 2>/dev/null
sleep 1
echo "=== SPAWN COMPOSER/ALLOCATOR ==="
$H spawn composer /vendor/bin/hdf_devhost -i 12 -n composer_host -p -8 -s 2 2>/dev/null
$H spawn allocator /vendor/bin/hdf_devhost -i 11 -n allocator_host 2>/dev/null
sleep 2
echo "=== PS ==="
$H ps 2>/dev/null | head -25
echo "=== SPAWN RENDER ==="
$H spawn render /system/bin/render_service 2>/dev/null
sleep 3
echo "=== PS @3s ==="
$H ps 2>/dev/null | head -25
sleep 4
echo "=== PS @7s ==="
$H ps 2>/dev/null | head -25
echo "=== TAIL RENDER (raw, first 20 non-hilog) ==="
$H tail render 800 2>/dev/null | grep -v HiLogBase | head -20
echo "=== TAIL COMPOSER ==="
$H tail composer 200 2>/dev/null | grep -v HiLogBase | head -10
echo "=== ANDROID ==="
getprop sys.boot_completed
cat /proc/uptime
echo "=== DONE ==="
