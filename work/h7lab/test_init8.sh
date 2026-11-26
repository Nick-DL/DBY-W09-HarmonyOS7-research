#!/system/bin/sh
H=/data/local/tmp/h7lab
chmod 755 $H
$H down 2>/dev/null
rm -rf /data/h7-lab
mkdir -p /data/h7-lab/upper-seed
tar xf /data/local/tmp/lab-upper.tar -C /data/h7-lab/upper-seed && echo SEED-OK
$H up 2>&1 | tail -5
echo "=== BOOT H7 INIT (manifest seed + fake sysrq) ==="
$H init
sleep 12
echo "=== PS ==="
$H ps 2>/dev/null | head -40
echo "=== KMSG TAIL ==="
tail -c 4000 /data/h7-lab/logs/h7-kmsg.log 2>/dev/null | tail -12
echo "=== INIT OUT ==="
tail -12 /data/h7-lab/logs/h7-init.out 2>/dev/null
echo "=== FAKE SYSRQ SIZE ==="
wc -c /data/h7-lab/logs/null 2>/dev/null
echo "=== ANDROID ==="
getprop sys.boot_completed
cat /proc/uptime
echo "=== DONE ==="
