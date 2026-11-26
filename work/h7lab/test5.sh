#!/system/bin/sh
H=/data/local/tmp/h7lab
echo "=== KILLALL ==="
$H killall 2>/dev/null
echo "=== SPAWN HILOGD ==="
$H spawn hilogd /system/bin/hilogd 2>/dev/null
sleep 2
$H ps 2>/dev/null
echo "=== SPAWN SAMGR (with hilogd up) ==="
$H spawn samgr /system/bin/samgr 2>/dev/null
sleep 2
$H ps 2>/dev/null
echo "=== SPAWN HDF/COMPOSER/ALLOC ==="
$H spawn hdf /system/bin/hdf_devmgr 2>/dev/null
$H spawn composer /vendor/bin/hdf_devhost -i 12 -n composer_host -p -8 -s 2 2>/dev/null
$H spawn allocator /vendor/bin/hdf_devhost -i 11 -n allocator_host 2>/dev/null
sleep 2
echo "=== PS ==="
$H ps 2>/dev/null
echo "=== SPAWN RENDER ==="
$H spawn render /system/bin/render_service 2>/dev/null
sleep 6
echo "=== PS-AFTER ==="
$H ps 2>/dev/null
echo "=== TAIL RENDER (no hilog spam) ==="
$H tail render 200 2>/dev/null | grep -v 'HiLogBase' | head -25
echo "=== TAIL HILOGD ==="
$H tail hilogd 40 2>/dev/null | grep -v 'HiLogBase' | head -15
echo "=== ANDROID CHECK ==="
getprop sys.boot_completed
echo "=== DONE ==="
