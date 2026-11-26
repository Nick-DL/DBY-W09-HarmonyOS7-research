#!/system/bin/sh
H=/data/local/tmp/h7lab
echo "=== KILLALL + HILOGD ==="
$H killall 2>/dev/null
$H spawn hilogd /system/bin/hilogd 2>/dev/null
sleep 2
echo "=== HILOG TOOL USAGE ==="
timeout 5 $H exec /system/bin/hilog -h 2>/dev/null | head -25
echo "=== H7 LOG DIRS ==="
$H exec /system/bin/sh -c 'ls -la /data/log /log 2>/dev/null; echo ---; ls -la /data 2>/dev/null | head -10' 2>/dev/null | grep -v HiLogBase | head -30
echo "=== START SERVICES ==="
$H spawn samgr /system/bin/samgr 2>/dev/null
sleep 1
$H spawn hdf /system/bin/hdf_devmgr 2>/dev/null
sleep 1
$H spawn render /system/bin/render_service 2>/dev/null
sleep 4
echo "=== PS ==="
$H ps 2>/dev/null
echo "=== HILOG DUMP (render/RS/composer) ==="
timeout 8 $H exec /system/bin/hilog -x 2>/dev/null | grep -viE 'HiLogBase' | grep -iE 'render|RS|composer|display|EGL|graphic' | tail -60
echo "=== HILOG DUMP tail ==="
timeout 8 $H exec /system/bin/hilog -x 2>/dev/null | grep -viE 'HiLogBase' | tail -20
echo "=== DONE ==="
