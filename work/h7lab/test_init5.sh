#!/system/bin/sh
H=/data/local/tmp/h7lab
chmod 755 $H
$H down 2>/dev/null
rm -rf /data/h7-lab
mkdir -p /data/h7-lab/upper-seed
tar xf /data/local/tmp/lab-upper.tar -C /data/h7-lab/upper-seed && echo SEED-OK
$H up >/dev/null 2>&1
echo "=== BOOTLOG ==="
tail -8 /data/h7-lab/logs/lab-boot.log 2>/dev/null
echo "=== BOOT H7 INIT ==="
$H init
sleep 15
echo "=== PS ==="
$H ps 2>/dev/null | head -40
echo "=== KMSG TAIL ==="
tail -c 4000 /data/h7-lab/logs/h7-kmsg.log 2>/dev/null | tail -15
echo "=== ANDROID ==="
getprop sys.boot_completed
cat /proc/uptime
echo "=== DONE ==="
