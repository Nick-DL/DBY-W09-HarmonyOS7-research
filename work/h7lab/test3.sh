#!/system/bin/sh
H=/data/local/tmp/h7lab
echo "=== PS-BEFORE ==="
$H ps 2>/dev/null
echo "=== HDF FOREGROUND (10s cap) ==="
timeout 10 $H exec /system/bin/hdf_devmgr 2>/dev/null
echo "HDF_EXIT=$?"
echo "=== SPAWN RENDER ==="
$H spawn render /system/bin/render_service 2>/dev/null
sleep 6
echo "=== PS-AFTER ==="
$H ps 2>/dev/null
echo "=== TAIL RENDER (filtered) ==="
$H tail render 600 2>/dev/null | grep -v HiLogBase | head -40
echo "=== DONE ==="
