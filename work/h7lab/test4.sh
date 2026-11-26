#!/system/bin/sh
H=/data/local/tmp/h7lab
echo "=== KILLALL ==="
$H killall 2>/dev/null
echo "=== SPAWN SAMGR ==="
$H spawn samgr /system/bin/samgr 2>/dev/null
sleep 2
$H ps 2>/dev/null
echo "=== HDF FOREGROUND RAW (8s cap) ==="
timeout 8 $H exec /system/bin/hdf_devmgr
echo "HDF_EXIT=$?"
echo "=== SPAWN HDF/COMPOSER/ALLOC ==="
$H spawn hdf /system/bin/hdf_devmgr 2>/dev/null
$H spawn composer /vendor/bin/hdf_devhost -i 12 -n composer_host -p -8 -s 2 2>/dev/null
$H spawn allocator /vendor/bin/hdf_devhost -i 11 -n allocator_host 2>/dev/null
sleep 2
echo "=== PS ==="
$H ps 2>/dev/null
echo "=== SPAWN RENDER ==="
$H spawn render /system/bin/render_service 2>/dev/null
sleep 5
echo "=== PS-AFTER ==="
$H ps 2>/dev/null
echo "=== RAW TAIL RENDER ==="
$H tail render 40 2>/dev/null | head -20
echo "=== RAW TAIL HDF ==="
$H tail hdf 30 2>/dev/null | head -15
echo "=== DONE ==="
