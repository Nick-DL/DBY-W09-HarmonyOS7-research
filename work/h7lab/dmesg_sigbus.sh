#!/system/bin/sh
H=/data/local/tmp/h7lab
$H killall 2>/dev/null
dmesg -c >/dev/null 2>&1
$H spawn samgr /system/bin/samgr 2>/dev/null
sleep 2
echo "=== DMESG SIGBUS INFO ==="
dmesg 2>/dev/null | grep -iE 'samgr|sigbus|user_fault|bbox' | head -40
echo "=== DONE ==="
