#!/system/bin/sh
H=/data/local/tmp/h7lab
timeout 8 $H trace /system/bin/samgr 2>/dev/null > /data/local/tmp/tr4.log
strings /data/local/tmp/tr4.log > /data/local/tmp/tr4.txt
echo "=== signal / maps / trace lines ==="
grep -aE 'signal|maps:|trace:' /data/local/tmp/tr4.txt | head -20
echo "=== last 30 syscall lines ==="
grep -aE 'SYSCALL|path:' /data/local/tmp/tr4.txt | tail -30
