#!/system/bin/sh
H=/data/local/tmp/h7lab
$H killall 2>/dev/null
echo "=== SAMGR 5s ==="
timeout 5 $H exec /system/bin/samgr 2>/dev/null
echo "SAMGR_EXIT=$?"
echo "=== HDF_DEVMGR 5s ==="
timeout 5 $H exec /system/bin/hdf_devmgr 2>/dev/null
echo "HDF_EXIT=$?"
echo "=== RENDER_SERVICE 5s ==="
timeout 5 $H exec /system/bin/render_service 2>/dev/null
echo "RENDER_EXIT=$?"
echo "=== PS ==="
$H ps 2>/dev/null
echo "=== DONE ==="
