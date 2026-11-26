#!/system/bin/sh
H=/data/local/tmp/h7lab
chmod 755 $H
echo "=== RESTART LAB WITH NEW SEED ==="
$H down 2>/dev/null
rm -rf /data/h7-lab
mkdir -p /data/h7-lab/upper-seed
tar xf /data/local/tmp/lab-upper.tar -C /data/h7-lab/upper-seed && echo SEED-OK
$H up 2>&1 | tail -6
echo "=== BOOT H7 INIT (PID1 in lab pid ns) ==="
$H init
echo "=== WAIT 6s ==="
sleep 6
echo "=== PS ==="
$H ps 2>/dev/null
echo "=== KMSG LOG (tail) ==="
tail -40 /data/h7-lab/logs/h7-kmsg.log 2>/dev/null
echo "=== INIT OUT (tail) ==="
tail -20 /data/h7-lab/logs/h7-init.out 2>/dev/null
echo "=== ANDROID ==="
getprop sys.boot_completed
cat /proc/uptime
echo "=== DONE ==="
