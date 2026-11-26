#!/system/bin/sh
H=/data/local/tmp/h7lab
echo "=== SPAWN SAMGR ==="
$H spawn samgr /system/bin/samgr 2>/dev/null
sleep 3
echo "=== PS ==="
$H ps 2>/dev/null
echo "=== TAIL SAMGR (filtered) ==="
$H tail samgr 400 2>/dev/null | grep -v HiLogBase | tail -30
echo "=== DONE ==="
