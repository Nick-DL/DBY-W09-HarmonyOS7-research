#!/system/bin/sh
H=/data/local/tmp/h7lab
echo "=== LAB BOOT LOG (tail) ==="
tail -12 /data/h7-lab/logs/lab-boot.log 2>/dev/null
echo "=== STUBS INSIDE H7 ROOT ==="
$H exec /system/bin/sh -c 'ls -l /system/lib64/libload_policy.z.so /system/lib64/init/libinit_bootDetector.z.so /system/lib64/reboot_trap.so 2>&1' 2>/dev/null | grep -v HiLogBase
echo "=== UPPER SEED CHECK ==="
$H exec /system/bin/sh -c 'ls -l /log/lab >/dev/null 2>&1; echo ok' 2>/dev/null | grep -v HiLogBase
echo "=== DONE ==="
