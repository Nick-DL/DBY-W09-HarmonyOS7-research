#!/system/bin/sh
H=/data/local/tmp/h7lab
chmod 755 $H
$H down 2>/dev/null
$H up >/dev/null 2>&1
echo "=== BOOT H7 INIT (traced) ==="
$H init
sleep 10
echo "=== PS ==="
$H ps 2>/dev/null | head -30
echo "=== KMSG TAIL ==="
tail -c 3000 /data/h7-lab/logs/h7-kmsg.log 2>/dev/null | tail -8
echo "=== INIT SYSCALLS TAIL ==="
tail -40 /data/h7-lab/logs/init-syscalls.log 2>/dev/null
echo "=== ANDROID ==="
getprop sys.boot_completed
cat /proc/uptime
echo "=== DONE ==="
