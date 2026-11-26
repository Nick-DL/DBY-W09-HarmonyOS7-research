#!/system/bin/sh
H=/data/local/tmp/h7lab
echo "=== param file size ==="
$H exec /system/bin/sh -c 'ls -l /dev/__parameters__/param_selinux /dev/__parameters__/param_sec_dac' 2>/dev/null | grep -v HiLogBase
echo "=== restart lab ==="
$H down 2>/dev/null
$H up >/dev/null 2>&1
$H status
echo "=== spawn samgr ==="
$H killall 2>/dev/null
$H spawn samgr /system/bin/samgr 2>/dev/null
sleep 3
echo "--- @3s ---"
$H ps 2>/dev/null
sleep 5
echo "--- @8s ---"
$H ps 2>/dev/null
echo "=== ANDROID ==="
getprop sys.boot_completed
cat /proc/uptime
echo "=== DONE ==="
