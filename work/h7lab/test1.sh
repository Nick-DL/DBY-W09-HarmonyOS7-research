#!/system/bin/sh
H=/data/local/tmp/h7lab
echo "=== STATUS ==="
$H status
echo "=== EXEC H7 SH ==="
$H exec /system/bin/sh -c 'id; echo ---root---; ls / | head -20; echo H7-LAB-OK'
echo "=== SPAWN SAMGR ==="
$H spawn samgr /system/bin/samgr
sleep 3
echo "=== PS ==="
$H ps
echo "=== TAIL SAMGR ==="
$H tail samgr 25
echo "=== DONE ==="
